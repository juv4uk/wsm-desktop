#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Offline behavioral test for the byte-exact WASI witness runner.
set -eu

ROOT="$(CDPATH= cd -P "$(dirname "$0")/.." && pwd)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/wsm-wasi-smoke-test.XXXXXX")"
trap 'rm -rf "$TMP_ROOT"' EXIT HUP INT TERM

BIN="$TMP_ROOT/bin"
WORK="$TMP_ROOT/work"
OUTSIDE="$TMP_ROOT/outside"
mkdir -p "$BIN" "$WORK" "$OUTSIDE"

cat > "$BIN/wasmtime" <<'FAKE_WASMTIME'
#!/bin/sh
set -eu

if [ "${1:-}" = "--version" ]; then
  printf '%s\n' 'wasmtime 51.0.0 (offline test runtime)'
  exit 0
fi
[ "${1:-}" = "run" ] || exit 97
shift

preopen=''
if [ "${1:-}" = "--dir" ]; then
  preopen="$2"
  shift 2
fi
printf '%s\n' "$preopen" > "$FAKE_PREOPEN_CAPTURE"

module="${1:?missing module}"
shift
printf '%s\n' "$module" > "$FAKE_MODULE_CAPTURE"
printf '%s\n' "$@" > "$FAKE_ARGS_CAPTURE"
cat > "$FAKE_STDIN_CAPTURE"
cat "$FAKE_STDOUT_FILE"
printf '%s' "${FAKE_STDERR_TEXT:-}" >&2
exit "${FAKE_EXIT_CODE:-0}"
FAKE_WASMTIME
chmod +x "$BIN/wasmtime"

printf '\000asm\001\000\000\000' > "$WORK/module.wasm"
printf 'expected stdout\n' > "$WORK/expected.bin"
cp "$WORK/expected.bin" "$WORK/actual.bin"
printf 'different stdout\n' > "$WORK/different.bin"
printf 'input payload' > "$WORK/expected-stdin.txt"
printf '\000A\377' > "$WORK/binary-stdin.bin"
cp "$WORK/expected.bin" "$OUTSIDE/outside-expected.bin"

export PATH="$BIN:$PATH"
export FAKE_MODULE_CAPTURE="$TMP_ROOT/module.capture"
export FAKE_ARGS_CAPTURE="$TMP_ROOT/args.capture"
export FAKE_STDIN_CAPTURE="$TMP_ROOT/stdin.capture"
export FAKE_PREOPEN_CAPTURE="$TMP_ROOT/preopen.capture"

# Exact stdout, explicitly terminated stdin, and reproducible input paths.
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
  FAKE_STDERR_TEXT='offline runtime diagnostic' \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" \
      --expect "$OUTSIDE/outside-expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --stdin-text 'input payload' \
      --output "$WORK/exact-witness.json"
)
printf 'input payload\n' > "$TMP_ROOT/expected-stdin.txt"
cmp "$TMP_ROOT/expected-stdin.txt" "$FAKE_STDIN_CAPTURE"
grep -Fxq "module.wasm" "$FAKE_MODULE_CAPTURE"
jq -e '
  .schema == "wsm-wasi-witness/1" and
  .runtime.name == "wasmtime" and
  .runtime.version == "51.0.0" and
  .command[0] == "wasmtime" and
  .input.transport == "stdin" and
  .input.bytes == 14 and
  .module.path == "module.wasm" and
  .expectation.path == "outside-expected.bin" and
  .comparison.byte_exact == true and
  .comparison.first_difference == null and
  .observed.exit_code == 0 and
  .ok == true and
  (.reasons | length) == 0
' "$WORK/exact-witness.json" >/dev/null

# stdin-file must preserve arbitrary bytes, including NUL and non-UTF-8 bytes.
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --stdin-file "$WORK/binary-stdin.bin" \
      --output "$WORK/file-witness.json"
)
cmp "$WORK/binary-stdin.bin" "$FAKE_STDIN_CAPTURE"
jq -e '.input.transport == "stdin" and .input.bytes == 3 and .ok == true' \
  "$WORK/file-witness.json" >/dev/null

# An explicitly empty file is still stdin, not argv with an absent transport.
: > "$WORK/empty-stdin.bin"
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --stdin-file "$WORK/empty-stdin.bin" \
      --output "$WORK/empty-stdin-witness.json"
)
test ! -s "$FAKE_STDIN_CAPTURE"
jq -e '.input.transport == "stdin" and .input.bytes == 0 and .ok == true' \
  "$WORK/empty-stdin-witness.json" >/dev/null

# argv transport must retain argument order and keep stdin distinct.
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --arg first --arg second \
      --output "$WORK/argv-witness.json"
)
printf 'first\nsecond\n' > "$TMP_ROOT/expected-args.txt"
cmp "$TMP_ROOT/expected-args.txt" "$FAKE_ARGS_CAPTURE"
jq -e '.input.transport == "argv" and .input.arguments == ["first","second"] and .ok == true' \
  "$WORK/argv-witness.json" >/dev/null

# The WASI preopen is included only when requested and remains a distinct argument.
mkdir -p "$WORK/preopen"
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --dir "$WORK/preopen" \
      --output "$WORK/preopen-witness.json"
)
grep -Fx "$WORK/preopen" "$FAKE_PREOPEN_CAPTURE" >/dev/null
jq -e '.command[2] == "--dir" and .command[3] == "'"$WORK"'/preopen" and .ok == true' \
  "$WORK/preopen-witness.json" >/dev/null

# A mismatch is a recorded failed witness, not a missing report.
set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/different.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --output "$WORK/mismatch-witness.json"
) >/dev/null 2>&1
mismatch_status=$?
set -e
[ "$mismatch_status" -eq 1 ]
jq -e '
  .ok == false and
  .comparison.byte_exact == false and
  .comparison.first_difference == 0 and
  (.reasons | length) == 1
' "$WORK/mismatch-witness.json" >/dev/null

# A pure truncation reports the first missing byte at the common prefix length.
printf 'abcdef' > "$WORK/expected-long.bin"
printf 'abc' > "$WORK/actual-short.bin"
set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual-short.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected-long.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --output "$WORK/truncated-witness.json"
) >/dev/null 2>&1
truncated_status=$?
set -e
[ "$truncated_status" -eq 1 ]
jq -e '.ok == false and .comparison.byte_exact == false and .comparison.first_difference == 3 and .comparison.expected_length == 6 and .comparison.actual_length == 3' \
  "$WORK/truncated-witness.json" >/dev/null

# A non-zero runtime exit is a failure even when stdout matches byte-for-byte.
set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" FAKE_EXIT_CODE=7 \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --output "$WORK/exit-witness.json"
) >/dev/null 2>&1
exit_status=$?
set -e
[ "$exit_status" -eq 1 ]
jq -e '.ok == false and .comparison.byte_exact == true and .observed.exit_code == 7 and .reasons[0] == "runtime exited 7"' \
  "$WORK/exit-witness.json" >/dev/null

# Runtime stdin and argv are mutually exclusive transports.
set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 51.0.0 \
      --stdin-text input --arg forbidden
) >/dev/null 2>&1
transport_status=$?
set -e
[ "$transport_status" -eq 2 ]

set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime --runtime-version 50.0.0
) >/dev/null 2>&1
version_status=$?
set -e
[ "$version_status" -eq 2 ]

set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/expected.bin" \
      --runtime wasmtime
) >/dev/null 2>&1
unnamed_version_status=$?
set -e
[ "$unnamed_version_status" -eq 2 ]

set +e
(
  cd "$WORK"
  FAKE_STDOUT_FILE="$WORK/actual.bin" \
    bash "$ROOT/scripts/wasi-smoke.sh" \
      --module "$WORK/module.wasm" --expect "$WORK/missing-expectation.bin" \
      --runtime wasmtime --runtime-version 51.0.0
) >/dev/null 2>&1
missing_expect_status=$?
set -e
[ "$missing_expect_status" -eq 2 ]

set +e
bash "$ROOT/scripts/wasi-smoke.sh" --module >/dev/null 2>&1
missing_option_status=$?
set -e
[ "$missing_option_status" -eq 2 ]

printf '%s\n' 'WASI_SMOKE_SHELL_SELFTEST_PASS'
