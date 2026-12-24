#!/usr/bin/env bash
# Уся збірка образу в kernel/tools/wsm_build.lpr (Pascal). Тут лише її
# компіляція й запуск: kernel/build-uefi-image.sh [тека виходу].
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
HOST="${FPC_HOST_COMPILER:-${FPC_KOI8U_REAL:-${FPC:-$(command -v fpc || true)}}}"
[[ -x "$HOST" ]] || { echo "K0-BUILD-FAIL: потрібен рідний FPC 3.3.1 (FPC_HOST_COMPILER)" >&2; exit 1; }
BUILD="$ROOT/kernel/out/build-tool"
mkdir -p "$BUILD"
"$HOST" -Mobjfpc -Sh -O2 -FU"$BUILD" -FE"$BUILD" "$ROOT/kernel/tools/wsm_build.lpr" > "$BUILD/compile.txt" 2>&1 || {
  cat "$BUILD/compile.txt" >&2
  exit 1
}
exec "$BUILD/wsm_build" "$ROOT" "${1:-$ROOT/kernel/out}"
