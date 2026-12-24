#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Execute through vy_wasm/vy_wasi and compare stdout byte-for-byte.
set -euo pipefail
export LC_ALL=C.UTF-8
module=''; expectation=''; runner='build/fpc/wsm_wasi_run'; preopen=''; output=''
stdin_text=''; stdin_text_set=false; stdin_file=''; guest_args=()
usage() {
  cat >&2 <<'USAGE'
Usage: wasi-smoke.sh --module FILE --expect FILE [--runner FILE]
  [--stdin-text TEXT | --stdin-file FILE | --arg ARG ...]
  [--dir PREOPEN] [--output FILE]
USAGE
}
fail() { echo "wasi-smoke: $*" >&2; exit 2; }
need_value() { (($# >= 2)) || fail "$1 requires a value"; }
while (($#)); do
  case "$1" in
    --module) need_value "$@"; module="$2"; shift 2 ;;
    --expect) need_value "$@"; expectation="$2"; shift 2 ;;
    --runner) need_value "$@"; runner="$2"; shift 2 ;;
    --dir) need_value "$@"; preopen="$2"; shift 2 ;;
    --stdin-text) need_value "$@"; stdin_text="$2"; stdin_text_set=true; shift 2 ;;
    --stdin-file) need_value "$@"; stdin_file="$2"; shift 2 ;;
    --arg) need_value "$@"; guest_args+=("$2"); shift 2 ;;
    --output) need_value "$@"; output="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) usage; fail "unknown argument: $1" ;;
  esac
done
[[ -n "$module" && -s "$module" ]] || fail "no WASM module: $module"
[[ -n "$expectation" && -f "$expectation" ]] || fail "no expectation file: $expectation"
runner_path="$(command -v "$runner" || true)"
[[ -n "$runner_path" && -x "$runner_path" ]] || fail "embedded runner not found: $runner"
[[ "$stdin_text_set" != true || -z "$stdin_file" ]] || fail "--stdin-text and --stdin-file are mutually exclusive"
if [[ "$stdin_text_set" == true || -n "$stdin_file" ]]; then
  (("${#guest_args[@]}" == 0)) || fail "guest argv and guest stdin are mutually exclusive"
fi
if [[ -n "$stdin_file" && ! -f "$stdin_file" ]]; then fail "no stdin file: $stdin_file"; fi
tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/wsm-wasi-smoke.XXXXXX")"
trap 'rm -rf "$tmpdir"' EXIT HUP INT TERM
actual="$tmpdir/stdout.bin"; stderr_file="$tmpdir/stderr.bin"; input_file="$tmpdir/stdin.bin"; stderr_tail="$tmpdir/stderr-tail.txt"
module_arg="$(realpath -- "$module")"; workspace="$(pwd -P)"
case "$module_arg" in
  "$workspace") module_arg='.' ;;
  "$workspace"/*) module_arg="${module_arg#"$workspace"/}" ;;
esac
cmd=("$runner_path" --module "$module_arg")
if [[ -n "$preopen" ]]; then cmd+=(--dir "$preopen"); fi
input_transport='argv'; has_stdin=false
if [[ "$stdin_text_set" == true ]]; then
  has_stdin=true; input_transport='stdin'
  case "$stdin_text" in
    *$'\n') printf '%s' "$stdin_text" > "$input_file" ;;
    *) printf '%s\n' "$stdin_text" > "$input_file" ;;
  esac
elif [[ -n "$stdin_file" ]]; then
  has_stdin=true; input_transport='stdin'; cp -- "$stdin_file" "$input_file"
fi
if [[ "$has_stdin" == true ]]; then cmd+=(--stdin-file "$input_file"); fi
for guest_arg in "${guest_args[@]}"; do cmd+=(--arg "$guest_arg"); done
runner_exit=0
if "${cmd[@]}" > "$actual" 2> "$stderr_file"; then runner_exit=0; else runner_exit=$?; fi
expected_length="$(wc -c < "$expectation" | tr -d ' ')"
actual_length="$(wc -c < "$actual" | tr -d ' ')"
expected_sha="$(sha256sum "$expectation" | cut -d' ' -f1)"
actual_sha="$(sha256sum "$actual" | cut -d' ' -f1)"
module_sha="$(sha256sum "$module" | cut -d' ' -f1)"
runner_sha="$(sha256sum "$runner_path" | cut -d' ' -f1)"
byte_exact=false; first_difference="$((expected_length < actual_length ? expected_length : actual_length))"
expected_at=''; actual_at=''
if cmp -s "$expectation" "$actual"; then
  byte_exact=true; first_difference_json='null'
else
  diff_line="$(cmp -l "$expectation" "$actual" | head -n1 || true)"
  if [[ -n "$diff_line" ]]; then read -r diff_byte _ <<< "$diff_line"; first_difference="$((diff_byte - 1))"; fi
  expected_at="$(dd if="$expectation" bs=1 skip="$first_difference" count=16 status=none 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
  actual_at="$(dd if="$actual" bs=1 skip="$first_difference" count=16 status=none 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
  first_difference_json="$first_difference"
fi
tail -c 400 "$stderr_file" > "$stderr_tail"
command_json="$(jq -n --args '$ARGS.positional' -- "${cmd[@]}")"
guest_args_json="$(jq -n --args '$ARGS.positional' -- "${guest_args[@]}")"
if [[ "$input_transport" == stdin ]]; then
  input_bytes="$(wc -c < "$input_file" | tr -d ' ')"
  input_sha="$(sha256sum "$input_file" | cut -d' ' -f1)"
  input_json="$(jq -n --arg transport stdin --argjson bytes "$input_bytes" --arg sha256 "$input_sha" '{transport:$transport,bytes:$bytes,sha256:$sha256}')"
else
  input_json="$(jq -n --argjson arguments "$guest_args_json" '{transport:"argv",arguments:$arguments}')"
fi
reasons=()
if ((runner_exit != 0)); then reasons+=("embedded runner exited $runner_exit"); fi
if [[ "$byte_exact" != true ]]; then reasons+=("stdout differs at byte $first_difference (expected $expected_length bytes, got $actual_length)"); fi
reasons_json="$(printf '%s\n' "${reasons[@]}" | jq -R -s 'split("\n") | map(select(length > 0))')"
ok=true
if ((runner_exit != 0)) || [[ "$byte_exact" != true ]]; then ok=false; fi
reproducible_path() {
  local path="$1" resolved cwd
  resolved="$(realpath -- "$path" 2>/dev/null)" || { basename -- "$path"; return; }
  cwd="$(pwd -P)"
  case "$resolved" in
    "$cwd") printf '%s\n' '.' ;;
    "$cwd"/*) printf '%s\n' "${resolved#"$cwd"/}" ;;
    *) basename -- "$path" ;;
  esac
}
module_label="$(reproducible_path "$module")"; expect_label="$(reproducible_path "$expectation")"
jq -S -n \
  --argjson command "$command_json" --argjson input "$input_json" \
  --arg module_path "$module_label" --arg module_sha256 "$module_sha" \
  --arg expectation_path "$expect_label" --arg expectation_sha256 "$expected_sha" \
  --arg runner_sha256 "$runner_sha" --argjson expectation_bytes "$expected_length" \
  --argjson exit_code "$runner_exit" --arg stdout_sha256 "$actual_sha" \
  --argjson stdout_bytes "$actual_length" --rawfile stderr_tail "$stderr_tail" \
  --argjson byte_exact "$byte_exact" --argjson first_difference "$first_difference_json" \
  --argjson expected_length "$expected_length" --argjson actual_length "$actual_length" \
  --arg expected_at_difference "$expected_at" --arg actual_at_difference "$actual_at" \
  --argjson ok "$ok" --argjson reasons "$reasons_json" \
  '{
    schema:"wsm-wasi-witness/2",
    engine:{name:"vy_wasm",host:"vy_wasi",runner_sha256:$runner_sha256},
    command:$command,input:$input,
    module:{path:$module_path,sha256:$module_sha256},
    expectation:{path:$expectation_path,sha256:$expectation_sha256,bytes:$expectation_bytes},
    observed:{exit_code:$exit_code,stdout_sha256:$stdout_sha256,stdout_bytes:$stdout_bytes,stderr_tail:$stderr_tail},
    comparison:{byte_exact:$byte_exact,first_difference:$first_difference,expected_length:$expected_length,actual_length:$actual_length,expected_at_difference:$expected_at_difference,actual_at_difference:$actual_at_difference},
    ok:$ok,reasons:$reasons
  }' > "$tmpdir/witness.json"
if [[ -n "$output" ]]; then
  out_dir="$(dirname "$output")"; mkdir -p "$out_dir"
  temp_output="$out_dir/.$(basename "$output").tmp.$$"
  cp "$tmpdir/witness.json" "$temp_output"; mv -f -- "$temp_output" "$output"
else
  cat "$tmpdir/witness.json"
fi
if [[ "$ok" != true ]]; then exit 1; fi
