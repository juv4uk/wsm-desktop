#!/bin/sh
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu
ROOT="$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/wsm-wasi-smoke-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM
BIN="$TMP_ROOT/bin"; WORK="$TMP_ROOT/work"; OUTSIDE="$TMP_ROOT/outside"
mkdir -p "$BIN" "$WORK" "$OUTSIDE"
cat > "$BIN/wsm-wasi-run" <<'FAKE_RUNNER'
#!/bin/sh
set -eu
module=''; stdin_file=''; preopen=''
: > "$FAKE_ARGS_CAPTURE"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --module) module="$2"; shift 2 ;;
    --stdin-file) stdin_file="$2"; shift 2 ;;
    --dir) preopen="$2"; shift 2 ;;
    --arg) printf '%s\n' "$2" >> "$FAKE_ARGS_CAPTURE"; shift 2 ;;
    *) exit 97 ;;
  esac
done
printf '%s\n' "$module" > "$FAKE_MODULE_CAPTURE"
printf '%s\n' "$preopen" > "$FAKE_PREOPEN_CAPTURE"
if [ -n "$stdin_file" ]; then cat "$stdin_file" > "$FAKE_STDIN_CAPTURE"; else : > "$FAKE_STDIN_CAPTURE"; fi
cat "$FAKE_STDOUT_FILE"
printf '%s' "${FAKE_STDERR_TEXT:-}" >&2
exit "${FAKE_EXIT_CODE:-0}"
FAKE_RUNNER
chmod +x "$BIN/wsm-wasi-run"
printf '\000asm\001\000\000\000' > "$WORK/module.wasm"
printf 'expected stdout\n' > "$WORK/expected.bin"
cp "$WORK/expected.bin" "$WORK/actual.bin"
printf 'different stdout\n' > "$WORK/different.bin"
printf 'input payload' > "$WORK/expected-stdin.txt"
printf '\000A\377' > "$WORK/binary-stdin.bin"
cp "$WORK/expected.bin" "$OUTSIDE/outside-expected.bin"
export FAKE_MODULE_CAPTURE="$TMP_ROOT/module.capture"
export FAKE_ARGS_CAPTURE="$TMP_ROOT/args.capture"
export FAKE_STDIN_CAPTURE="$TMP_ROOT/stdin.capture"
export FAKE_PREOPEN_CAPTURE="$TMP_ROOT/preopen.capture"
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" FAKE_STDERR_TEXT='offline runner diagnostic' \
   bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
   --module "$WORK/module.wasm" --expect "$OUTSIDE/outside-expected.bin" \
   --stdin-text 'input payload' --output "$WORK/exact-witness.json"
)
printf 'input payload\n' > "$TMP_ROOT/expected-stdin.txt"
cmp "$TMP_ROOT/expected-stdin.txt" "$FAKE_STDIN_CAPTURE"
grep -Fxq "module.wasm" "$FAKE_MODULE_CAPTURE"
jq -e '.schema == "wsm-wasi-witness/2" and .engine.name == "vy_wasm" and .engine.host == "vy_wasi" and .input.transport == "stdin" and .input.bytes == 14 and .module.path == "module.wasm" and .expectation.path == "outside-expected.bin" and .comparison.byte_exact == true and .comparison.first_difference == null and .observed.exit_code == 0 and .ok == true and (.reasons | length) == 0' "$WORK/exact-witness.json" >/dev/null
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --stdin-file "$WORK/binary-stdin.bin" \
  --output "$WORK/file-witness.json"
)
cmp "$WORK/binary-stdin.bin" "$FAKE_STDIN_CAPTURE"
jq -e '.input.transport == "stdin" and .input.bytes == 3 and .ok == true' "$WORK/file-witness.json" >/dev/null
: > "$WORK/empty-stdin.bin"
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --stdin-file "$WORK/empty-stdin.bin" \
  --output "$WORK/empty-witness.json"
)
test ! -s "$FAKE_STDIN_CAPTURE"
jq -e '.input.transport == "stdin" and .input.bytes == 0 and .ok == true' "$WORK/empty-witness.json" >/dev/null
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --arg first --arg second \
  --output "$WORK/argv-witness.json"
)
printf 'first\nsecond\n' > "$TMP_ROOT/expected-args.txt"
cmp "$TMP_ROOT/expected-args.txt" "$FAKE_ARGS_CAPTURE"
jq -e '.input.transport == "argv" and .input.arguments == ["first","second"] and .ok == true' "$WORK/argv-witness.json" >/dev/null
mkdir -p "$WORK/preopen"
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --dir "$WORK/preopen" \
  --output "$WORK/preopen-witness.json"
)
grep -Fx "$WORK/preopen" "$FAKE_PREOPEN_CAPTURE" >/dev/null
jq -e '.command | index("--dir") != null' "$WORK/preopen-witness.json" >/dev/null
set +e
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/different.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --output "$WORK/mismatch-witness.json"
) >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 1 ]
jq -e '.ok == false and .comparison.byte_exact == false and .comparison.first_difference == 0 and (.reasons | length) == 1' "$WORK/mismatch-witness.json" >/dev/null
printf 'abcdef' > "$WORK/expected-long.bin"; printf 'abc' > "$WORK/short.bin"
set +e
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/short.bin" bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected-long.bin" --output "$WORK/truncated-witness.json"
) >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 1 ]
jq -e '.comparison.first_difference == 3 and .comparison.expected_length == 6 and .comparison.actual_length == 3' "$WORK/truncated-witness.json" >/dev/null
set +e
(
 cd "$WORK"
 FAKE_STDOUT_FILE="$WORK/actual.bin" FAKE_EXIT_CODE=7 bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" \
  --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --output "$WORK/exit-witness.json"
) >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 1 ]
jq -e '.ok == false and .comparison.byte_exact == true and .observed.exit_code == 7' "$WORK/exit-witness.json" >/dev/null
set +e
bash "$ROOT/scripts/wasi-smoke.sh" --runner "$BIN/wsm-wasi-run" --module "$WORK/module.wasm" --expect "$WORK/expected.bin" --stdin-text input --arg forbidden >/dev/null 2>&1
status=$?
set -e
[ "$status" -eq 2 ]
printf '%s\n' 'WASI_SMOKE_SHELL_SELFTEST_PASS'
