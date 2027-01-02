#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/previews

sudo chmod a+rw /dev/kvm
image="system-images;android-35;google_apis;x86_64"
sdkmanager "emulator" "$image"
export ANDROID_AVD_HOME="$RUNNER_TEMP/avd"
mkdir -p "$ANDROID_AVD_HOME"
avdmanager create avd -n aust -k "$image" --device pixel_6 --force \
    --path "$ANDROID_AVD_HOME/aust.avd" <<< no
test -f "$ANDROID_AVD_HOME/aust.avd/config.ini"
# Keep the emulator and avdmanager on the same metadata directory across SDK versions.
if [[ ! -f "$ANDROID_AVD_HOME/aust.ini" ]]; then
    printf 'avd.ini.encoding=UTF-8\npath=%s\ntarget=android-35\n' "$ANDROID_AVD_HOME/aust.avd" >"$ANDROID_AVD_HOME/aust.ini"
fi
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
emulator -list-avds
emulator -avd aust -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader >build/emulator.log 2>&1 &
emulator_pid=$!
trap 'adb emu kill >/dev/null 2>&1 || true' EXIT
for _ in {1..120}; do
    if ! kill -0 "$emulator_pid" 2>/dev/null; then
        tail -60 build/emulator.log
        exit 1
    fi
    if [[ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == "1" ]]; then
        break
    fi
    sleep 2
done
test "$(adb shell getprop sys.boot_completed | tr -d '\r')" = "1"
adb shell input keyevent 82
for setting in window_animation_scale transition_animation_scale animator_duration_scale; do
    adb shell settings put global "$setting" 0
done
adb install -r "$(find build/outputs/apk/debug -name '*.apk' -print -quit)"
adb install -r "$(find build/outputs/apk/androidTest -name '*.apk' -print -quit)"
package=com.nanqiao.aust.helper
adb shell cmd locale set-app-locales "$package" --user 0 --locales zh-Hans-CN
current_focus() {
    adb shell dumpsys window | sed -n '/mCurrentFocus=/p'
}
# A stalled Pixel Launcher can put its system dialog over the next activity.
clear_launcher_dialog() {
    case "$1" in
        *"Not Responding: com.google.android.apps.nexuslauncher"*)
            adb shell am force-stop com.google.android.apps.nexuslauncher
            ;;
    esac
}
run_tests() {
    clear_launcher_dialog "$(current_focus)"
    adb shell am instrument -w -r "$@" "$package.test/androidx.test.runner.AndroidJUnitRunner" | tee build/instrumentation.log
    if ! grep -q 'OK (' build/instrumentation.log; then
        adb exec-out screencap -p >build/previews/test-failure.png
        adb logcat -d -s AndroidRuntime:E | tail -60
        exit 1
    fi
}
work_test="$package.DeviceTest#assignmentActionsStayVisibleWhileEditing"
square_test="$package.DeviceTest#squareSearchAndDetail"
# Start home navigation with a fresh window before the search and dialog IME scenarios.
run_tests -e configured true -e notClass "$work_test,$square_test"
run_tests -e class "$square_test"
run_tests -e class "$work_test"
for screen in today study account activities login timetable exams activity-detail activity-work; do
    adb exec-out run-as "$package" cat "files/$screen.png" > "build/previews/$screen.png"
    test -s "build/previews/$screen.png"
done
# Exercise a fresh install of the optimized APK with a disposable runner-only key.
adb uninstall "$package.test"
adb uninstall "$package"
smoke_dir=$(mktemp -d "$RUNNER_TEMP/aust-smoke.XXXXXXXX")
export SMOKE_PASSWORD="$(openssl rand -hex 20)"
keytool -genkeypair -keystore "$smoke_dir/smoke.p12" -storetype PKCS12 \
    -storepass:env SMOKE_PASSWORD -keypass:env SMOKE_PASSWORD -alias smoke \
    -keyalg RSA -keysize 2048 -validity 1 -dname "CN=Android Emulator" -noprompt
"$ANDROID_HOME/build-tools/36.0.0/apksigner" sign --ks "$smoke_dir/smoke.p12" \
    --ks-pass env:SMOKE_PASSWORD --out "$smoke_dir/smoke.apk" build/AUSTHelper-unsigned.apk
unset SMOKE_PASSWORD
adb install "$smoke_dir/smoke.apk"
adb shell cmd locale set-app-locales "$package" --user 0 --locales zh-Hans-CN
# Capture the whole display, including the status bar, in both appearances.
capture_release() {
    local mode=$1 screenshot=$2 focus
    adb shell cmd uimode night "$mode"
    adb shell am force-stop "$package"
    adb shell am start -W -n "$package/.MainActivity"
    for _ in {1..12}; do
        sleep 2
        adb shell pidof "$package" >/dev/null || break
        focus=$(current_focus)
        case "$focus" in
            *" $package/"*"MainActivity"*)
                adb exec-out screencap -p >"build/$screenshot.png"
                if [[ "$(current_focus)" == "$focus" && -s "build/$screenshot.png" ]]; then
                    mv "build/$screenshot.png" build/previews/
                    return 0
                fi
                ;;
            *) clear_launcher_dialog "$focus" ;;
        esac
    done
    current_focus
    adb logcat -d -s AndroidRuntime:E | tail -60
    return 1
}
capture_release no light
capture_release yes dark
