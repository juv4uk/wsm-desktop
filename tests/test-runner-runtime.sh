#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Поведінкова перевірка hosted-runner guard на ізольованих репозиторіях.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

make_fixture() {
  local target="$1"
  mkdir -p "$target/.github/workflows" "$target/.github/actions/fpc" "$target/scripts" "$target/tools/pascal" "$target/ui"
  printf '%s\\n' 'all:' > "$target/tools/pascal/Makefile"
  printf '%s\\n' 'all:' > "$target/ui/Makefile"
  cat > "$target/.github/workflows/fpc-build.yml" <<'YAML'
name: FPC
jobs:
  build:
    steps:
      - uses: actions/checkout@v7
      - run: fpc -iV
YAML
  cat > "$target/.github/actions/fpc/action.yml" <<'YAML'
name: FPC toolchain
runs:
  using: composite
  steps:
    - shell: bash
      run: echo "install pinned compiler"
YAML
  cat > "$target/scripts/wasi-smoke.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "native shell helper"
SH
}

expect_rejected() {
  local target="$1"
  local label="$2"
  if WSM_RUNNER_GUARD_ROOT="$target" bash "$ROOT/scripts/check-runner-runtime.sh" >"$TMP/output" 2>&1; then
    printf 'FAIL: runner guard accepted %s\n' "$label" >&2
    return 1
  fi
  if ! grep -q 'RUNNER-RUNTIME-FAIL' "$TMP/output"; then
    printf 'FAIL: runner guard rejected %s for an unrelated reason\n' "$label" >&2
    cat "$TMP/output" >&2
    return 1
  fi
  printf 'OK: rejected %s\n' "$label"
}

clean="$TMP/clean"
make_fixture "$clean"
WSM_RUNNER_GUARD_ROOT="$clean" bash "$ROOT/scripts/check-runner-runtime.sh" >"$TMP/output"
grep -q 'RUNNER-RUNTIME-PASS' "$TMP/output"
printf 'OK: accepts FPC and Bash only\n'

relative_python="$TMP/relative-python"
make_fixture "$relative_python"
printf '%s\n' '      - run: .venv/bin/python3 -m unittest' >> "$relative_python/.github/workflows/fpc-build.yml"
expect_rejected "$relative_python" "Python invoked through a relative virtualenv path"

nested_awk="$TMP/nested-awk"
make_fixture "$nested_awk"
printf '%s\n' '      - run: result="$(awk "END { print NR }" sample)"' >> "$nested_awk/.github/workflows/fpc-build.yml"
expect_rejected "$nested_awk" "AWK nested inside command substitution"

python="$TMP/python"
make_fixture "$python"
printf '%s\n' '      - run: python3 -m unittest' >> "$python/.github/workflows/fpc-build.yml"
expect_rejected "$python" "Python runner command"

awk="$TMP/awk"
make_fixture "$awk"
printf '%s\n' "      - run: awk 'END { print NR }' sample" >> "$awk/.github/workflows/fpc-build.yml"
expect_rejected "$awk" "AWK runner command"

setup_python="$TMP/setup-python"
make_fixture "$setup_python"
printf '%s\n' '      - uses: actions/setup-python@v7' >> "$setup_python/.github/workflows/fpc-build.yml"
expect_rejected "$setup_python" "setup-python action"

pip="$TMP/pip"
make_fixture "$pip"
printf '%s\n' 'pip install sample' >> "$pip/scripts/wasi-smoke.sh"
expect_rejected "$pip" "pip helper command"

make_awk="$TMP/make-awk"
make_fixture "$make_awk"
printf '%s\\n' $'\\t@awk "END { print NR }" sample' >> "$make_awk/tools/pascal/Makefile"
expect_rejected "$make_awk" "AWK invoked by a hosted Makefile"

make_python="$TMP/make-python"
make_fixture "$make_python"
printf '%s\\n' $'\\t@.venv/bin/python3 -m unittest' >> "$make_python/ui/Makefile"
expect_rejected "$make_python" "Python invoked by a hosted Makefile"

printf 'RUNNER-GUARD-SELFTEST-PASS\n'
