#!/bin/bash
set -euo pipefail

export PATH="${CARGO_HOME:-$HOME/.cargo}/bin:$PATH"
manifest="$SRCROOT/../product/entry/src/main/cpp/rust/Cargo.toml"
export CARGO_TARGET_DIR="$TARGET_TEMP_DIR/cargo"
archives=()
for arch in $ARCHS; do
    case "$PLATFORM_NAME-$arch" in
        iphoneos-arm64) target=aarch64-apple-ios ;;
        iphonesimulator-arm64) target=aarch64-apple-ios-sim ;;
        iphonesimulator-x86_64) target=x86_64-apple-ios ;;
        *) echo "error: Unsupported platform $PLATFORM_NAME ($arch)" >&2; exit 1 ;;
    esac
    cargo build --release --locked --target "$target" --manifest-path "$manifest"
    archives+=("$CARGO_TARGET_DIR/$target/release/libaust_study.a")
done
xcrun lipo -create "${archives[@]}" -output "$DERIVED_FILE_DIR/libaust_study.a"
