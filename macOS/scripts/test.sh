#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$PROJECT_DIR/scripts/sync_assets.py" --check
python3 "$PROJECT_DIR/Tests/test_asset_pipeline.py"
BUILD_DIR="$PROJECT_DIR/.build"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"
shopt -s nullglob
SOURCES=("$PROJECT_DIR/Nook/AppDelegate.swift" "$PROJECT_DIR"/Nook/Models/*.swift "$PROJECT_DIR"/Nook/Pet/*.swift)
mkdir -p "$BUILD_DIR/ModuleCache"
MODE="${1:-core}"
if [ "$MODE" = "--runtime" ] || [ "$MODE" = "--soak" ]; then
    TEST_NAME="NookRuntimeChecks"
    if [ "$MODE" = "--soak" ]; then TEST_NAME="NookSoakChecks"; fi
    TEST_SOURCE="$PROJECT_DIR/Tests/$TEST_NAME.swift"
    OUTPUT="$BUILD_DIR/$TEST_NAME.app/Contents/MacOS/$TEST_NAME"
    mkdir -p "$(dirname "$OUTPUT")" "$BUILD_DIR/$TEST_NAME.app/Contents/Resources"
else
    TEST_SOURCE="$PROJECT_DIR/Tests/NookCoreTests.swift"
    OUTPUT="$BUILD_DIR/NookCoreTests"
fi
xcrun swiftc -D DEBUG -swift-version 6 -parse-as-library \
    -sdk "$SDK_PATH" -target "$ARCH-apple-macosx13.0" \
    -module-cache-path "$BUILD_DIR/ModuleCache" \
    -framework AppKit -framework SwiftUI \
    "${SOURCES[@]}" "$TEST_SOURCE" \
    -o "$OUTPUT"
if [ "$MODE" = "--runtime" ] || [ "$MODE" = "--soak" ]; then
    APP_PATH="$BUILD_DIR/$TEST_NAME.app"
    cp "$PROJECT_DIR/Nook/Info.plist" "$APP_PATH/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleExecutable $TEST_NAME" "$APP_PATH/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.nook.tests.$TEST_NAME" "$APP_PATH/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $TEST_NAME" "$APP_PATH/Contents/Info.plist"
    if [ -d "$BUILD_DIR/Nook.app/Contents/Resources" ]; then
        ditto "$BUILD_DIR/Nook.app/Contents/Resources" "$APP_PATH/Contents/Resources"
    fi
    codesign --force --sign - "$APP_PATH"
    printf 'Runtime check app built: %s\n' "$APP_PATH"
else
    "$OUTPUT" "$@"
fi
