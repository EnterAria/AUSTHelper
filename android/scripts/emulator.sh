#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/previews

sudo chmod a+rw /dev/kvm
image="system-images;android-35;google_apis;x86_64"
sdkmanager "emulator" "$image"
echo no | avdmanager create avd -n aust -k "$image" --device pixel_6 --force
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
emulator -avd aust -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect >build/emulator.log 2>&1 &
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
adb shell am instrument -w -r "$package.test/androidx.test.runner.AndroidJUnitRunner" | tee build/instrumentation.log
grep -q 'OK (' build/instrumentation.log
for screen in today timetable exams; do
    adb exec-out run-as "$package" cat "files/$screen.png" > "build/previews/$screen.png"
    test -s "build/previews/$screen.png"
done
adb shell cmd uimode night yes
adb shell am force-stop "$package"
adb shell am start -W -n "$package/.MainActivity"
sleep 3
adb shell pidof "$package"
adb exec-out screencap -p >build/previews/dark.png
