#!/usr/bin/env bash
set -euo pipefail

APP_NAME="ClipShelf"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION_FILE="$ROOT_DIR/VERSION"
APP_VERSION="1.6.0"
if [[ -f "$VERSION_FILE" ]]; then
  APP_VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"
fi
BUILD_NUMBER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$ROOT_DIR/Resources/Info.plist" 2>/dev/null || echo "1")"
if command -v git >/dev/null 2>&1 && [[ -d "$ROOT_DIR/.git" ]]; then
  GIT_COUNT="$(git -C "$ROOT_DIR" rev-list --count HEAD 2>/dev/null || true)"
  if [[ -n "$GIT_COUNT" ]]; then
    BUILD_NUMBER="$GIT_COUNT"
  fi
fi

DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
ZIP_OUT="$DIST_DIR/${APP_NAME}-v${APP_VERSION}-macOS.zip"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: Building a native macOS .app bundle requires macOS with Xcode Command Line Tools."
  echo "Current source version: ClipShelf v$APP_VERSION (build $BUILD_NUMBER)"
  echo "On your Mac, run:"
  echo "  xcode-select --install   # if Swift is not yet installed"
  echo "  ./build_app.sh --install"
  exit 1
fi

if ! command -v swift >/dev/null 2>&1; then
  echo "Error: 'swift' not found. Install Xcode Command Line Tools first:"
  echo "  xcode-select --install"
  exit 1
fi

BUILD_ARGS=(-c release --package-path "$ROOT_DIR")
if swift build --help 2>/dev/null | grep -q -- '--build-system'; then
  BUILD_ARGS+=(--build-system native)
fi

echo "==> Building $APP_NAME v$APP_VERSION (build $BUILD_NUMBER, Release)..."
swift build "${BUILD_ARGS[@]}"

BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: Built executable not found at $BIN_PATH"
  exit 1
fi

echo "==> Assembling $APP_NAME.app v$APP_VERSION bundle..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [[ -x /usr/libexec/PlistBuddy ]]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$APP_BUNDLE/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP_BUNDLE/Contents/Info.plist"
fi

if command -v iconutil >/dev/null 2>&1; then
  echo "==> Generating AppIcon.icns..."
  swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
  iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET_DIR"
fi

echo "==> Ad-hoc code signing..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Built successfully: $APP_NAME v$APP_VERSION (build $BUILD_NUMBER) -> $APP_BUNDLE"

if [[ "${1:-}" == "--zip" ]]; then
  echo "==> Creating versioned archive: $ZIP_OUT..."
  rm -f "$ZIP_OUT"
  ditto -c -k --keepParent "$APP_BUNDLE" "$ZIP_OUT"
  echo "==> Created: $ZIP_OUT"
elif [[ "${1:-}" == "--install" ]]; then
  echo "==> Installing $APP_NAME v$APP_VERSION to /Applications/$APP_NAME.app..."
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
  echo "==> Launching /Applications/$APP_NAME.app..."
  open "/Applications/$APP_NAME.app"
  echo "Done! ClipShelf v$APP_VERSION is running — look for the clipboard icon in your menu bar or press Shift+Command+V."
else
  echo ""
  echo "To install and launch $APP_NAME v$APP_VERSION:"
  echo "  ./build_app.sh --install"
  echo "To create a distributable macOS zip:"
  echo "  ./build_app.sh --zip"
  echo "Or open directly:"
  echo "  pkill -x $APP_NAME || true && open \"$APP_BUNDLE\""
fi
