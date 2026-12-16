#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Поведінкова перевірка hosted-runner guard на ізольованих репозиторіях.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

make_fixture() {
  local target="$1"
  mkdir -p "$target/.github/workflows" "$target/.github/actions/fpc" "$target/scripts" "$target/kernel"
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



cache_builder="$TMP/cache-builder"
make_fixture "$cache_builder"
printf '%s\n' 'awk "END { print NR }" sample' > "$cache_builder/scripts/build-bazar-cache.sh"
expect_rejected "$cache_builder" "AWK in Bazar cache builder"

bootloader_fetch="$TMP/bootloader-fetch"
make_fixture "$bootloader_fetch"
printf '%s\n' 'python3 -m http.server' > "$bootloader_fetch/kernel/fetch-bootloader.sh"
expect_rejected "$bootloader_fetch" "Python in nested UEFI bootloader helper"

package_install="$TMP/package-install"
make_fixture "$package_install"
printf '%s\n' 'sudo apt-get install -y python3 gawk' >> "$package_install/.github/workflows/fpc-build.yml"
expect_rejected "$package_install" "runner package installation of Python/AWK"

printf 'RUNNER-GUARD-SELFTEST-PASS\n'
