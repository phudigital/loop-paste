#!/bin/zsh
# Build "Loop Paste.app" (universal arm64 + x86_64) bằng swiftc, không cần Xcode.
set -euo pipefail
cd "$(dirname "$0")"

APP="Loop Paste.app"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/looppaste-build.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -parse-as-library \
    -target "$ARCH-apple-macos13.0" \
    Sources/*.swift -o "$TMP/LoopPaste-$ARCH"
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$TMP"/LoopPaste-* -output "$APP/Contents/MacOS/LoopPaste"
cp Info.plist "$APP/Contents/Info.plist"
VER="$(tr -d '[:space:]' < VERSION)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VER" -c "Set :CFBundleVersion $VER" "$APP/Contents/Info.plist"
[ -n "${LP_REPO:-}" ] && /usr/libexec/PlistBuddy -c "Set :LPUpdateRepo $LP_REPO" "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Ký ad-hoc kèm "designated requirement" cố định theo bundle id: macOS nhận ra đây vẫn là cùng một app
# sau mỗi lần build/cập nhật, nên không bắt cấp lại quyền Giám sát đầu vào (mặc định ad-hoc gắn theo mã băm, đổi mỗi lần build).
BID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
codesign --force --sign - --requirements "=designated => identifier \"$BID\"" "$APP"
echo "OK → $PWD/$APP (v$VER)"
