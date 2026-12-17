#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
EXECUTABLE="macMender"
# BUILD_VARIANT=dev makes "macMender Dev", which keeps its own settings and permissions and can
# be installed beside the released app.
if [[ "${BUILD_VARIANT:-}" == "dev" ]]; then
  APP_NAME="macMender Dev"
  BUNDLE_ID="${BUNDLE_ID:-com.ryan.macMender.dev}"
else
  APP_NAME="macMender"
  BUNDLE_ID="${BUNDLE_ID:-com.ryan.macMender}"
fi
MIN_SYSTEM_VERSION="14.0"
ICON_NAME="AppIcon"
BUILD_CONFIGURATION="${BUILD_CONFIGURATION:-debug}"
STRIP_RELEASE_BINARY="${STRIP_RELEASE_BINARY:-1}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_FILE="$ROOT_DIR/VERSION"
DIST_DIR="$ROOT_DIR/dist"
# Spotlight skips folders whose names end in .noindex, so a development build is never offered
# in place of the copy installed in /Applications.
BUILD_DIR="$DIST_DIR/build.noindex"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

if [[ ! -f "$VERSION_FILE" ]]; then
  echo "missing version file: $VERSION_FILE" >&2
  exit 2
fi

APP_VERSION="${APP_VERSION:-$(tr -d '[:space:]' < "$VERSION_FILE")}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"

if [[ ! "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "APP_VERSION must use major.minor.patch format" >&2
  exit 2
fi

if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+([.][0-9]+){0,2}$ ]]; then
  echo "BUILD_NUMBER must contain one to three period-separated integers" >&2
  exit 2
fi

SWIFT_BUILD_ARGS=""
if [[ "$BUILD_CONFIGURATION" == "release" ]]; then
  SWIFT_BUILD_ARGS="-c release"
elif [[ "$BUILD_CONFIGURATION" != "debug" ]]; then
  echo "BUILD_CONFIGURATION must be debug or release" >&2
  exit 2
fi

cd "$ROOT_DIR"
if [[ "$MODE" != "--build-only" && "$MODE" != "build-only" ]]; then
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
fi

swift build $SWIFT_BUILD_ARGS
BUILD_BINARY="$(swift build $SWIFT_BUILD_ARGS --show-bin-path)/$EXECUTABLE"
BUILD_PRODUCTS_DIR="$(swift build $SWIFT_BUILD_ARGS --show-bin-path)"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

while IFS= read -r -d '' resource_bundle; do
  cp -R "$resource_bundle" "$APP_RESOURCES/"
done < <(find "$BUILD_PRODUCTS_DIR" -maxdepth 1 -type d -name '*.bundle' -print0)

if [[ "$BUILD_CONFIGURATION" == "release" && "$STRIP_RELEASE_BINARY" == "1" ]]; then
  # Remove local symbols from release packages after copying the executable and
  # before signing. Debug/dev builds keep symbols for local diagnostics.
  /usr/bin/strip -x "$APP_BINARY"
fi

# SwiftPM records the deployment target as the SDK the app was built with. macOS reads that
# as "built for an old system" and draws the app with its previous look: no Liquid Glass
# sidebar or controls. Record the SDK that was really used, before signing.
SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version 2>/dev/null || true)"
if [[ -n "$SDK_VERSION" ]] && command -v vtool >/dev/null 2>&1; then
  vtool -set-build-version macos "$MIN_SYSTEM_VERSION" "$SDK_VERSION" -replace -output "$APP_BINARY" "$APP_BINARY"
fi

if [[ -f "$ROOT_DIR/Sources/macMender/Resources/PrivacyInfo.xcprivacy" ]]; then
  cp "$ROOT_DIR/Sources/macMender/Resources/PrivacyInfo.xcprivacy" "$APP_RESOURCES/PrivacyInfo.xcprivacy"
fi

# Compiles the layered Icon Composer file: Liquid Glass, dark, clear, and tinted versions for
# macOS 26 and later, and a flat AppIcon.icns for earlier ones.
if ! ICON_LOG="$(xcrun actool "$ROOT_DIR/Design/$ICON_NAME.icon" --compile "$APP_RESOURCES" \
  --app-icon "$ICON_NAME" --platform macosx --minimum-deployment-target "$MIN_SYSTEM_VERSION" \
  --output-partial-info-plist "$BUILD_DIR/icon-info.plist" 2>&1)"; then
  echo "$ICON_LOG" >&2
  echo "The app icon needs Xcode 26 or later." >&2
  exit 1
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>$ICON_NAME</string>
  <key>CFBundleIconName</key>
  <string>$ICON_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$APP_VERSION</string>
  <key>CFBundleVersion</key>
  <string>$BUILD_NUMBER</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSDownloadsFolderUsageDescription</key>
  <string>Cleaning scans Downloads for disk images and installer packages. Only items you select and confirm are moved to Trash.</string>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>macOS requires Location access before an app can show the name of your Wi-Fi network. Your location is never read or stored.</string>
  <key>NSAudioCaptureUsageDescription</key>
  <string>macOS requires this before an app can change the volume of one app on its own. Sound is played straight back, and is never recorded.</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>Used only to turn Bluetooth on and off from the menu bar.</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

SIGN_IDENTITY="${CODE_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F '"' '/Developer ID Application|Apple Development/ { print $2; exit }' || true)"
fi

if [[ -n "$SIGN_IDENTITY" ]]; then
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"
else
  codesign --force --deep --sign - "$APP_BUNDLE"
fi

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --fresh|fresh)
    CONFIG_DIR="$HOME/Library/Application Support/${APP_NAME/ /-}"
    BACKUP_DIR="$CONFIG_DIR.backup.$(date +%Y%m%d%H%M%S)"
    if [[ -d "$CONFIG_DIR" ]]; then
      mv "$CONFIG_DIR" "$BACKUP_DIR"
      echo "Moved existing config to $BACKUP_DIR"
    fi
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  --build-only|build-only)
    ;;
  *)
    echo "usage: $0 [run|--fresh|--debug|--logs|--telemetry|--verify|--build-only]" >&2
    exit 2
    ;;
esac
