#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$PROJECT_DIR/scripts/sync_assets.py" --check
BUILD_DIR="$PROJECT_DIR/.build"
APP_PATH="$BUILD_DIR/Nook.app"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"
shopt -s nullglob
SOURCES=("$PROJECT_DIR"/Nook/*.swift "$PROJECT_DIR"/Nook/Models/*.swift "$PROJECT_DIR"/Nook/Pet/*.swift)

mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources" "$BUILD_DIR/ModuleCache"

xcrun swiftc \
    -D DEBUG -swift-version 6 \
    -parse-as-library \
    -g \
    -sdk "$SDK_PATH" \
    -target "$ARCH-apple-macosx13.0" \
    -module-cache-path "$BUILD_DIR/ModuleCache" \
    -framework AppKit \
    -framework SwiftUI \
    "${SOURCES[@]}" \
    -o "$APP_PATH/Contents/MacOS/Nook"

cp "$PROJECT_DIR/Nook/Info.plist" "$APP_PATH/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleExecutable Nook" "$APP_PATH/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.nook.desktop" "$APP_PATH/Contents/Info.plist"

# Without Xcode's asset compiler, bundle each single-PNG image set by asset name.
shopt -s nullglob
for image_set in "$PROJECT_DIR"/Nook/Assets.xcassets/*.imageset; do
    asset_name="$(basename "$image_set" .imageset)"
    images=("$image_set"/*.png)
    rm -f "$APP_PATH/Contents/Resources/$asset_name.png"
    if [ "${#images[@]}" -gt 1 ]; then
        printf 'Use one PNG per image set with this build script: %s\n' "$image_set" >&2
        exit 1
    fi
    if [ "${#images[@]}" -eq 1 ]; then
        cp "${images[0]}" "$APP_PATH/Contents/Resources/$asset_name.png"
    fi
done

printf 'APPL????' > "$APP_PATH/Contents/PkgInfo"
codesign --force --sign - "$APP_PATH"
printf 'Build succeeded\n%s\n' "$APP_PATH"
