#!/bin/zsh
# Phát hành bản mới lên GitHub Releases để app (macOS + Windows) tự cập nhật.
#   1. Sửa số phiên bản trong file VERSION (vd. 2.1.0)
#   2. ./release.sh "Ghi chú thay đổi…"
# Cần: gh đã đăng nhập; repo LP_REPO (mặc định phudigital/loop-paste) đã tồn tại và để public
# (repo riêng tư thì app không đọc được bản phát hành nếu không có token).
set -euo pipefail
cd "$(dirname "$0")"
VER="$(tr -d '[:space:]' < VERSION)"
REPO="${LP_REPO:-phudigital/loop-paste}"
NOTES="${1:-Loop Paste $VER}"
export LP_REPO="$REPO"

if gh release view "v$VER" --repo "$REPO" >/dev/null 2>&1; then
  echo "Đã có release v$VER trên $REPO — hãy tăng số trong VERSION." >&2; exit 1
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/looppaste-release.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

./build.sh
ditto -c -k --keepParent "Loop Paste.app" "$TMP/LoopPaste-$VER-macOS.zip"

ASSETS=("$TMP/LoopPaste-$VER-macOS.zip")
if [ "${SKIP_WINDOWS:-0}" != "1" ]; then
  ./windows/build.sh
  cp windows/dist/LoopPaste.exe "$TMP/LoopPaste-$VER-Windows.exe"
  ASSETS+=("$TMP/LoopPaste-$VER-Windows.exe")
fi

gh release create "v$VER" --repo "$REPO" --title "Loop Paste $VER" --notes "$NOTES" "${ASSETS[@]}"
echo "Đã phát hành v$VER → https://github.com/$REPO/releases/tag/v$VER"
