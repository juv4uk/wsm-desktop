#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Host-side negative/positive tests for the K0 BootInfo -> GOP adapter.
set -euo pipefail

KERNEL_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$KERNEL_DIR/.." && pwd)"
OUT="${WSM_KERNEL_TEST_OUT:-$KERNEL_DIR/build/host-test}"
FPC="${FPC:-fpc}"

fail() {
  printf 'WSM-KERNEL-HOST-TEST-FAIL: %s\n' "$1" >&2
  exit 1
}

actual_version="$("$FPC" -iV | tr -d '\r')"
[[ "$actual_version" == "3.2.2" ]] || fail "expected host FPC 3.2.2, got $actual_version"

rm -rf "$OUT"
mkdir -p "$OUT/units" "$OUT/bin"
"$FPC" -Mobjfpc -Sh -O- \
  -Fu"$KERNEL_DIR/src" \
  -FU"$OUT/units" -FE"$OUT/bin" \
  "$KERNEL_DIR/tests/wsm_kernel_entry_selftest.lpr" \
  > "$OUT/compile.txt" 2>&1 || {
    cat "$OUT/compile.txt" >&2
    fail "host self-test did not compile"
  }

[[ -x "$OUT/bin/wsm_kernel_entry_selftest" ]] || fail "self-test executable missing"
"$OUT/bin/wsm_kernel_entry_selftest" | tee "$OUT/result.txt"
grep -Fq "WSM_KERNEL_ENTRY_SELFTEST=PASS" "$OUT/result.txt" || fail "self-test pass marker missing"
