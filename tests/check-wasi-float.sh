#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Decode a real WebAssembly binary and report only numeric float types/opcodes.
set -euo pipefail

usage() {
  echo "usage: $0 [--report|--strict] module.wasm" >&2
  exit 2
}

mode=--report
case "${1:-}" in
  --report|--strict)
    mode="$1"
    shift
    ;;
esac
[[ $# -eq 1 ]] || usage
module=$1
[[ -s "$module" ]] || {
  echo "WASM_FLOAT_CHECK_ERROR: module is missing or empty: $module" >&2
  exit 2
}
command -v wasm-objdump >/dev/null 2>&1 || {
  echo "WASM_FLOAT_CHECK_ERROR: wabt (wasm-objdump) is required" >&2
  exit 2
}

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
if ! wasm-objdump -x -d "$module" >"$tmp"; then
  echo "WASM_FLOAT_CHECK_ERROR: wasm-objdump could not decode $module" >&2
  exit 2
fi

findings=0
body_findings=0
module_findings=0
current_function=none
in_code=0
declare -A affected_bodies=()

echo "WASM_FLOAT_REPORT module=$(basename "$module") mode=$mode"

while IFS= read -r line || [[ -n "$line" ]]; do
  case "$line" in
    Code\[*|Code\ Disassembly:*)
      in_code=1
      current_function=none
      ;;
    [[:alpha:]]*\[*)
      in_code=0
      current_function=none
      ;;
  esac

  # WABT prints function headers in both section-detail form
  # ("- func[12] size=...") and disassembly form ("000123 func[12] <name>:").
  if (( in_code )) && [[ "$line" =~ func\[([0-9]+)\] ]]; then
    current_function="${BASH_REMATCH[1]}"
    continue
  fi

  if (( in_code )); then
    # The right side of a disassembly row contains a decoded instruction or
    # local declaration. Raw immediate bytes on the left are never searched.
    if [[ "$line" =~ \|[[:space:]]*(.*)$ ]]; then
      decoded="${BASH_REMATCH[1]}"
      if [[ "$decoded" =~ (^|[^[:alnum:]_])(f32|f64)(x[0-9]+)?([^[:alnum:]_]|$) ]]; then
        findings=$((findings + 1))
        body_findings=$((body_findings + 1))
        affected_bodies["$current_function"]=1
        printf 'FLOAT body[%s] %s\n' "$current_function" "$decoded"
      fi
    fi
  else
    # WABT's decoded section details expose function signatures and globals.
    # Data payload bytes are not printed by -x -d, avoiding string false hits.
    if [[ "$line" =~ ^[[:space:]]*-[[:space:]]*(type|global)\[[0-9]+\].* ]] &&
       [[ "$line" =~ (^|[^[:alnum:]_])(f32|f64)(x[0-9]+)?([^[:alnum:]_]|$) ]]; then
      findings=$((findings + 1))
      module_findings=$((module_findings + 1))
      printf 'FLOAT module %s\n' "$line"
    fi
  fi
done <"$tmp"

body_count=${#affected_bodies[@]}
printf 'WASM_FLOAT_SUMMARY findings=%s module_types_or_globals=%s body_findings=%s affected_bodies=%s\n' \
  "$findings" "$module_findings" "$body_findings" "$body_count"

if [[ "$mode" == "--strict" && "$findings" -ne 0 ]]; then
  echo "WASM_FLOAT_STRICT_FAIL: float types or opcodes cross the WASI boundary" >&2
  exit 1
fi

echo "WASM_FLOAT_CHECK_PASS"
