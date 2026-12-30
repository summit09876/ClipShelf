#!/usr/bin/env bash
set -euo pipefail

APP_NAME="ClipShelf"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Error: Building a native macOS .app bundle requires macOS with Xcode Command Line Tools."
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

echo "==> Building $APP_NAME (Release)..."
swift build "${BUILD_ARGS[@]}"

BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/$APP_NAME"
if [[ ! -f "$BIN_PATH" ]]; then
  echo "Error: Built executable not found at $BIN_PATH"
  exit 1
fi

echo "==> Assembling $APP_NAME.app bundle..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if command -v iconutil >/dev/null 2>&1; then
  echo "==> Generating AppIcon.icns..."
  swift "$ROOT_DIR/scripts/generate_icon.swift" "$ICONSET_DIR"
  iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
  rm -rf "$ICONSET_DIR"
fi

echo "==> Ad-hoc code signing..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Built successfully: $APP_BUNDLE"

if [[ "${1:-}" == "--install" ]]; then
  echo "==> Installing to /Applications/$APP_NAME.app..."
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "/Applications/$APP_NAME.app"
  echo "==> Launching /Applications/$APP_NAME.app..."
  open "/Applications/$APP_NAME.app"
  echo "Done! Look for the clipboard icon in your menu bar or press Shift+Command+V."
else
  echo ""
  echo "To install and launch:"
  echo "  ./build_app.sh --install"
  echo "Or open directly:"
  echo "  open \"$APP_BUNDLE\""
fi
