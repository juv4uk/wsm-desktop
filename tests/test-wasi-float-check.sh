#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
checker="$root/tests/check-wasi-float.sh"
fixtures="$root/tests/fixtures/wasi-float"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

command -v wat2wasm >/dev/null 2>&1 || {
  echo "WASM_FLOAT_TEST_ERROR: wat2wasm is required" >&2
  exit 2
}
command -v wasm-objdump >/dev/null 2>&1 || {
  echo "WASM_FLOAT_TEST_ERROR: wasm-objdump is required" >&2
  exit 2
}

wat2wasm "$fixtures/float.wat" -o "$tmp/float.wasm"
wat2wasm "$fixtures/memory-copy-fill.wat" -o "$tmp/memory-copy-fill.wasm"
wat2wasm "$fixtures/integer-immediate.wat" -o "$tmp/integer-immediate.wasm"
wat2wasm --enable-simd "$fixtures/simd-float.wat" -o "$tmp/simd-float.wasm"

bash "$checker" --report "$tmp/float.wasm" >"$tmp/float-report"
grep -Fq 'FLOAT module' "$tmp/float-report"
grep -Fq 'FLOAT body[' "$tmp/float-report"
grep -Fq 'f64.load' "$tmp/float-report"
grep -Fq 'f32.const' "$tmp/float-report"
grep -Fq 'i32.trunc_sat_f32_s' "$tmp/float-report"

bash "$checker" --report "$tmp/simd-float.wasm" >"$tmp/simd-report"
grep -Fq 'FLOAT body[' "$tmp/simd-report"
grep -Fq 'f32x4.add' "$tmp/simd-report"
if bash "$checker" --strict "$tmp/simd-float.wasm" >"$tmp/simd-strict-report" 2>&1; then
  echo "FAIL: strict mode accepted a SIMD float opcode" >&2
  exit 1
fi
grep -Fq 'WASM_FLOAT_STRICT_FAIL' "$tmp/simd-strict-report"

if bash "$checker" --strict "$tmp/float.wasm" >"$tmp/strict-report" 2>&1; then
  echo "FAIL: strict mode accepted float types and instructions" >&2
  exit 1
fi
grep -Fq 'WASM_FLOAT_STRICT_FAIL' "$tmp/strict-report"

bash "$checker" --strict "$tmp/memory-copy-fill.wasm" >"$tmp/bulk-report"
grep -Fq 'findings=0' "$tmp/bulk-report"
grep -Fq 'WASM_FLOAT_CHECK_PASS' "$tmp/bulk-report"

bash "$checker" --strict "$tmp/integer-immediate.wasm" >"$tmp/integer-report"
grep -Fq 'findings=0' "$tmp/integer-report"
grep -Fq 'WASM_FLOAT_CHECK_PASS' "$tmp/integer-report"

printf '%s\n' 'WASM_FLOAT_CHECK_TEST_PASS: scalar/SIMD float rejected; memory.copy/fill and integer immediate accepted'
