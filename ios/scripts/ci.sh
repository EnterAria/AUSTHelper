#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build
manifest="../product/entry/src/main/cpp/rust/Cargo.toml"
cargo build --manifest-path "$manifest" --locked --release --target-dir "$PWD/build/host"
xcrun --sdk macosx swiftc -swift-version 5 -import-objc-header Config/AustStudy.h \
    Core/*.swift Shared/*.swift Tests/main.swift -L build/host/release -laust_study -o build/check
build/check "$PWD/build/ui-test.json"
plutil -lint AUSTHelper.xcodeproj/project.pbxproj Config/*.plist Config/*.entitlements

common=(-project AUSTHelper.xcodeproj -scheme AUSTHelper -derivedDataPath "$PWD/build/DerivedData"
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO)
xcodebuild "${common[@]}" -configuration Release -destination 'generic/platform=iOS' \
    CURRENT_PROJECT_VERSION="${GITHUB_RUN_NUMBER:-1}" build
device=build/DerivedData/Build/Products/Release-iphoneos/AUSTHelper.app
test -f "$device/PlugIns/StudyWidgets.appex/StudyWidgets"
xcrun lipo "$device/AUSTHelper" -verify_arch arm64
xcrun lipo "$device/PlugIns/StudyWidgets.appex/StudyWidgets" -verify_arch arm64
test ! -e "$device/embedded.mobileprovision"
login_config=$(plutil -extract AUSTMobileJwKey raw "$device/Info.plist")
test -z "$login_config"

# Keep the widget build for signing with an App Group. A Personal Team can
# re-sign the standalone app without requesting app group entitlements.
package=$(mktemp -d "$PWD/build/ipa.XXXXXXXX")
trap 'rm -rf "$package"' EXIT
mkdir -p "$package/Payload"
app="$package/Payload/AUSTHelper.app"
ditto "$device" "$app"
(cd "$package" && zip -qryX AUSTHelper-Widgets.ipa Payload)
rm -r "$app/PlugIns"
plutil -remove AUSTAppGroup "$app/Info.plist"
(cd "$package" && zip -qryX AUSTHelper.ipa Payload)
mv "$package"/*.ipa build/
for ipa in build/*.ipa; do
    unzip -tq "$ipa"
    if unzip -Z1 "$ipa" | grep -Ei 'LocalJwConfig|\.mobileprovision|\.p12$|\.pem$|\.key$'; then
        exit 1
    fi
done
shasum -a 256 build/*.ipa

xcodebuild "${common[@]}" -configuration Debug -destination 'generic/platform=iOS Simulator' \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build
sim=build/DerivedData/Build/Products/Debug-iphonesimulator/AUSTHelper.app
device_id=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
phones = [d for key in sorted(runtimes, reverse=True) if ".iOS-26" in key
          for d in runtimes[key] if d["name"].startswith("iPhone")]
print(phones[0]["udid"] if phones else "")
')
if [[ -n "$device_id" ]]; then
    xcrun simctl bootstatus "$device_id" -b
    xcrun simctl install "$device_id" "$sim"
    bundle=$(plutil -extract CFBundleIdentifier raw "$sim/Info.plist")
    xcrun simctl launch "$device_id" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
    sleep 5
    xcrun simctl io "$device_id" screenshot build/today.png
    xcrun simctl ui "$device_id" appearance dark
    sleep 2
    xcrun simctl io "$device_id" screenshot build/dark.png
    container=$(xcrun simctl get_app_container "$device_id" "$bundle" data)
    mkdir -p "$container/Library/Application Support"
    cp build/ui-test.json "$container/Library/Application Support/"
    xcrun simctl ui "$device_id" appearance light
    for route in classes grades exams study account activities activity-detail activity-work; do
        SIMCTL_CHILD_AUST_UI_TEST_URL="austhelper://$route" xcrun simctl launch --terminate-running-process \
            "$device_id" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
        sleep 5
        xcrun simctl io "$device_id" screenshot "build/$route.png"
    done
    xcrun simctl ui "$device_id" content_size accessibility-medium
    sleep 2
    xcrun simctl io "$device_id" screenshot build/activity-work-large.png
    xcrun simctl ui "$device_id" content_size large
    if cmp -s build/classes.png build/exams.png; then
        echo "::error::Schedule and exam previews have identical screenshots"
        exit 1
    fi
    xcrun simctl terminate "$device_id" "$bundle"
    xcodebuild -project AUSTHelper.xcodeproj -scheme NavigationUITests -configuration Debug \
        -derivedDataPath "$PWD/build/DerivedData" -destination "platform=iOS Simulator,id=$device_id" \
        -parallel-testing-enabled NO COMPILER_INDEX_STORE_ENABLE=NO test
    # Verify the configured login form with a placeholder in the simulator only.
    plutil -replace AUSTMobileJwKey -string "sample" "$sim/Info.plist"
    xcrun simctl install "$device_id" "$sim"
    SIMCTL_CHILD_AUST_UI_TEST_URL="austhelper://login" xcrun simctl launch \
        "$device_id" "$bundle" -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
    sleep 5
    xcrun simctl io "$device_id" screenshot build/login.png
    xcrun simctl terminate "$device_id" "$bundle"
else
    echo "::warning::No iOS 26 simulator runtime installed on this runner."
fi
