#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Thin compatibility entry point; build orchestration lives in the FPC program.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILDER="$ROOT/build/fpc/wsm_build_uefi_image"
[[ -x "$BUILDER" ]] || {
  echo "K0-BUILD-FAIL: compile tools/pascal/wsm_build_uefi_image.pas first" >&2
  exit 1
}
export WSM_BUILD_ROOT="$ROOT"
exec "$BUILDER" "$@"
