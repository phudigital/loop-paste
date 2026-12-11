#!/bin/zsh
# Build bản Windows (LoopPaste.exe, .NET Framework 4.5 → chạy trên Windows 8 trở lên) ngay trên Mac.
# Không cần cài gì sẵn: nếu máy chưa có `dotnet`, script tải .NET SDK vào thư mục tạm, build xong thì xoá.
# Repo cập nhật: biến LP_REPO (mặc định phudigital/loop-paste). Phiên bản: file ../VERSION.
set -euo pipefail
cd "$(dirname "$0")"
VER="$(tr -d '[:space:]' < ../VERSION)"
REPO="${LP_REPO:-phudigital/loop-paste}"
OUT="$PWD/dist"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/looppaste-win.XXXXXX")"
trap 'rm -rf "$TMP" obj bin BuildInfo.cs' EXIT
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1 DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1
export NUGET_PACKAGES="$TMP/nuget" DOTNET_CLI_HOME="$TMP/home"
# Mọi file tạm của dotnet/MSBuild cũng nằm trong $TMP để xoá sạch khi xong; không giữ build server chạy nền.
export TMPDIR="$TMP/t" MSBUILDDISABLENODEREUSE=1 DOTNET_CLI_DO_NOT_USE_MSBUILD_SERVER=1
mkdir -p "$TMPDIR"

if command -v dotnet >/dev/null 2>&1; then
  DOTNET=dotnet
else
  echo "→ Tải .NET SDK tạm vào $TMP …"
  curl -fsSL https://dot.net/v1/dotnet-install.sh -o "$TMP/dotnet-install.sh"
  bash "$TMP/dotnet-install.sh" --channel 8.0 --install-dir "$TMP/dotnet" --no-path >/dev/null
  DOTNET="$TMP/dotnet/dotnet"
fi

cat > BuildInfo.cs <<CS
namespace LoopPaste {
    static class BuildInfo {
        public const string Version = "$VER";
        public const string Repo = "$REPO";
    }
}
CS

"$DOTNET" build LoopPaste.csproj -c Release -nologo -v q -p:LoopPasteVersion="$VER" -nodeReuse:false --disable-build-servers -o "$TMP/out"
"$DOTNET" build-server shutdown >/dev/null 2>&1 || true
mkdir -p "$OUT"
cp "$TMP/out/LoopPaste.exe" "$OUT/LoopPaste.exe"
echo "OK → $OUT/LoopPaste.exe (v$VER, repo $REPO)"
