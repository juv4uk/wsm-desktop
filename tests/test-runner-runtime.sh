#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Поведінкова перевірка hosted-runner guard на ізольованих репозиторіях.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

make_fixture() {
  local target="$1"
  mkdir -p "$target/.github/workflows" "$target/.github/actions/fpc" "$target/scripts" "$target/tests" "$target/kernel" "$target/tools/pascal" "$target/ui"
  printf '%s\n' 'all:' > "$target/tools/pascal/Makefile"
  printf '%s\n' 'all:' > "$target/ui/Makefile"
  cat > "$target/.github/workflows/fpc-build.yml" <<'YAML'
name: FPC
jobs:
  build:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
      - uses: ./.github/actions/fpc-only-runner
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
  cat > "$target/scripts/check-python-budget.sh" <<'SH'
#!/bin/sh
set -eu
budget=$(cat tools/python-budget.txt)
printf '%s\n' "$budget"
SH
  cat > "$target/scripts/test-icon-generator-cli.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "icon generator CLI helper"
SH
  cat > "$target/scripts/check-integration-boundary.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "integration boundary helper"
SH
  cat > "$target/scripts/check-runner-runtime.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "runner guard helper"
SH
  cat > "$target/scripts/apt-drop-microsoft.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "apt source preparation helper"
SH
  cat > "$target/tests/test-apt-sources.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "apt source test helper"
SH
  cat > "$target/tests/test-bazar-nix-base32.sh" <<'SH'
#!/bin/sh
set -eu
printf '%s\n' "native Bazar Nix32 helper"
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

missing_fpc_lock="$TMP/missing-fpc-only-lock"
make_fixture "$missing_fpc_lock"
sed -i '/fpc-only-runner/d' "$missing_fpc_lock/.github/workflows/fpc-build.yml"
expect_rejected "$missing_fpc_lock" "checkout job without the FPC-only runner lock"

missing_inline_lock="$TMP/missing-inline-fpc-lock"
make_fixture "$missing_inline_lock"
cat >> "$missing_inline_lock/.github/workflows/fpc-build.yml" <<'YAML'
  artifact:
    runs-on: ubuntu-24.04
    steps:
      - run: echo "artifact job"
YAML
expect_rejected "$missing_inline_lock" "runner job without checkout or inline FPC-only path lock"

valid_inline_lock="$TMP/valid-inline-fpc-lock"
make_fixture "$valid_inline_lock"
cat >> "$valid_inline_lock/.github/workflows/fpc-build.yml" <<'YAML'
  artifact:
    runs-on: ubuntu-24.04
    steps:
      - name: Set FPC-only command path
        shell: bash
        run: |
          py=py''thon
          pypy=py''py
          pip=p''ip
          printf '%s\n' "$deny_dir" >> "$GITHUB_PATH"
          exit 126
YAML
WSM_RUNNER_GUARD_ROOT="$valid_inline_lock" bash "$ROOT/scripts/check-runner-runtime.sh" >"$TMP/output"
grep -q 'RUNNER-RUNTIME-PASS' "$TMP/output"
printf 'OK: accepts a complete no-checkout FPC-only bootstrap\n'

# The only checkout-free exception is a tightly allowlisted, read-only
# GitHub metadata workflow. Ordinary no-checkout jobs still need the FPC lock.
metadata_only="$TMP/metadata-only"
make_fixture "$metadata_only"
rm "$metadata_only/.github/workflows/fpc-build.yml"
cat > "$metadata_only/.github/workflows/no-agent-app-attribution.yml" <<'YAML'
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# WSM-RUNNER: trusted-readonly-metadata-workflow
name: Required public app attribution gate
on:
  pull_request_target:
    branches: [main]
  workflow_dispatch:
    inputs:
      pr_number:
        required: true
        type: string
permissions:
  issues: read
jobs:
  audit:
    runs-on: ubuntu-24.04
    steps:
      - name: Read pull request metadata
        env:
          GH_TOKEN: ${{ github.token }}
        run: gh api "repos/owner/repo/issues/1"
YAML
cat > "$metadata_only/.github/workflows/public-app-attribution-guard.yml" <<'YAML'
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# WSM-RUNNER: trusted-readonly-metadata-workflow
name: Public object attribution audit
on:
  issues:
    types: [opened]
  issue_comment:
    types: [created]
  pull_request_review:
    types: [submitted]
  pull_request_review_comment:
    types: [created]
permissions:
  issues: read
  pull-requests: read
jobs:
  audit:
    runs-on: ubuntu-24.04
    steps:
      - name: Read public object metadata
        env:
          GH_TOKEN: ${{ github.token }}
        run: gh api "repos/owner/repo/issues/1"
YAML
WSM_RUNNER_GUARD_ROOT="$metadata_only" bash "$ROOT/scripts/check-runner-runtime.sh" >"$TMP/output"
grep -q 'RUNNER-METADATA-ONLY-PASS .github/workflows/no-agent-app-attribution.yml' "$TMP/output"
grep -q 'RUNNER-METADATA-ONLY-PASS .github/workflows/public-app-attribution-guard.yml' "$TMP/output"
grep -q 'RUNNER-RUNTIME-PASS' "$TMP/output"
printf 'OK: accepts only the two read-only metadata workflow allowlist entries\n'

metadata_write="$TMP/metadata-write"
cp -a "$metadata_only" "$metadata_write"
sed -i 's/issues: read/issues: write/' "$metadata_write/.github/workflows/no-agent-app-attribution.yml"
expect_rejected "$metadata_write" "metadata-only workflow with write permissions"

metadata_unlisted="$TMP/metadata-unlisted"
cp -a "$metadata_only" "$metadata_unlisted"
cp "$metadata_unlisted/.github/workflows/no-agent-app-attribution.yml" "$metadata_unlisted/.github/workflows/other-no-checkout.yml"
expect_rejected "$metadata_unlisted" "unlisted checkout-free workflow"

metadata_untrusted_event="$TMP/metadata-untrusted-event"
cp -a "$metadata_only" "$metadata_untrusted_event"
sed -i 's/pull_request_target:/pull_request:/' "$metadata_untrusted_event/.github/workflows/no-agent-app-attribution.yml"
expect_rejected "$metadata_untrusted_event" "metadata workflow triggered by untrusted pull_request event"

broken_inline_lock="$TMP/broken-inline-fpc-lock"
cp -a "$valid_inline_lock" "$broken_inline_lock"
sed -i '/pip=p/d' "$broken_inline_lock/.github/workflows/fpc-build.yml"
expect_rejected "$broken_inline_lock" "no-checkout runner with an incomplete Python-family quarantine"

apt_helper_python="$TMP/apt-helper-python"
make_fixture "$apt_helper_python"
printf '%s\n' 'python3 -m unittest' > "$apt_helper_python/scripts/apt-drop-microsoft.sh"
expect_rejected "$apt_helper_python" "Python in apt source preparation helper"

apt_test_awk="$TMP/apt-test-awk"
make_fixture "$apt_test_awk"
printf '%s\n' 'awk "END { print NR }" sample' > "$apt_test_awk/tests/test-apt-sources.sh"
expect_rejected "$apt_test_awk" "AWK in apt source test helper"


integration_helper_python="$TMP/integration-helper-python"
make_fixture "$integration_helper_python"
printf '%s\n' 'python3 -m unittest' > "$integration_helper_python/scripts/check-integration-boundary.sh"
expect_rejected "$integration_helper_python" "Python in the profile-guard integration helper"

runner_guard_helper_awk="$TMP/runner-guard-helper-awk"
make_fixture "$runner_guard_helper_awk"
printf '%s\n' 'awk "END { print NR }" sample' > "$runner_guard_helper_awk/scripts/check-runner-runtime.sh"
expect_rejected "$runner_guard_helper_awk" "AWK in the runner-guard helper"


python_shebang="$TMP/python-shebang"
make_fixture "$python_shebang"
printf '%s\n' '#!/usr/bin/python3' 'print("legacy interpreter")' > "$python_shebang/scripts/wasi-smoke.sh"
expect_rejected "$python_shebang" "direct Python interpreter shebang"

env_python_shebang="$TMP/env-python-shebang"
make_fixture "$env_python_shebang"
printf '%s\n' '#!/usr/bin/env python3' 'print("legacy interpreter")' > "$env_python_shebang/scripts/wasi-smoke.sh"
expect_rejected "$env_python_shebang" "env-based Python interpreter shebang"

versioned_env_shebang="$TMP/versioned-env-shebang"
make_fixture "$versioned_env_shebang"
printf '%s\n' '#!/usr/bin/env -S pypy3.11' 'print("legacy interpreter")' > "$versioned_env_shebang/scripts/wasi-smoke.sh"
expect_rejected "$versioned_env_shebang" "versioned PyPy env shebang"

awk_shebang="$TMP/awk-shebang"
make_fixture "$awk_shebang"
printf '%s\n' '#!/usr/bin/awk -f' '{ print $0 }' > "$awk_shebang/scripts/wasi-smoke.sh"
expect_rejected "$awk_shebang" "shebang interpreter is blocked"

relative_python="$TMP/relative-python"
make_fixture "$relative_python"
printf '%s\n' '      - run: .venv/bin/python3 -m unittest' >> "$relative_python/.github/workflows/fpc-build.yml"
expect_rejected "$relative_python" "Python through a relative virtualenv path"

absolute_python="$TMP/absolute-python"
make_fixture "$absolute_python"
printf '%s\n' '      - run: /usr/bin/python3 -m unittest' >> "$absolute_python/.github/workflows/fpc-build.yml"
expect_rejected "$absolute_python" "Python through an absolute executable path"

nested_awk="$TMP/nested-awk"
make_fixture "$nested_awk"
printf '%s\n' '      - run: result="$(awk "END { print NR }" sample)"' >> "$nested_awk/.github/workflows/fpc-build.yml"
expect_rejected "$nested_awk" "AWK nested inside command substitution"

alternative_awk="$TMP/alternative-awk"
make_fixture "$alternative_awk"
printf '%s\n' '      - run: goawk "END { print NR }" sample' >> "$alternative_awk/.github/workflows/fpc-build.yml"
expect_rejected "$alternative_awk" "alternative AWK executable"

python_version="$TMP/python-version"
make_fixture "$python_version"
printf '%s\n' '      - run: python3.11 -m unittest' >> "$python_version/.github/workflows/fpc-build.yml"
expect_rejected "$python_version" "versioned Python runner command"

pypy_version="$TMP/pypy-version"
make_fixture "$pypy_version"
printf '%s\n' '      - run: pypy3.11 -m unittest' >> "$pypy_version/.github/workflows/fpc-build.yml"
expect_rejected "$pypy_version" "versioned PyPy runner command"

pip_version="$TMP/pip-version"
make_fixture "$pip_version"
printf '%s\n' '      - run: pip3.11 install sample' >> "$pip_version/scripts/wasi-smoke.sh"
expect_rejected "$pip_version" "versioned pip helper command"

python="$TMP/python"
make_fixture "$python"
printf '%s\n' '      - run: python3 -m unittest' >> "$python/.github/workflows/fpc-build.yml"
expect_rejected "$python" "Python runner command"
awk="$TMP/awk"
make_fixture "$awk"
printf '%s\n' "      - run: awk 'END { print NR }' sample" >> "$awk/.github/workflows/fpc-build.yml"
expect_rejected "$awk" "AWK runner command"

nested_shell_python="$TMP/nested-shell-python"
make_fixture "$nested_shell_python"
printf '%s\n' "      - run: bash -c 'python3 -m unittest'" >> "$nested_shell_python/.github/workflows/fpc-build.yml"
expect_rejected "$nested_shell_python" "Python hidden in a quoted bash -c payload"

nested_shell_awk="$TMP/nested-shell-awk"
make_fixture "$nested_shell_awk"
printf '%s\n' '      - run: sh -c "awk END { print NR } sample"' >> "$nested_shell_awk/.github/workflows/fpc-build.yml"
expect_rejected "$nested_shell_awk" "AWK hidden in a quoted sh -c payload"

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

make_awk="$TMP/make-awk"
make_fixture "$make_awk"
printf '\t@awk "END { print NR }" sample\n' >> "$make_awk/tools/pascal/Makefile"
expect_rejected "$make_awk" "AWK invoked by a hosted Pascal Makefile"

make_python="$TMP/make-python"
make_fixture "$make_python"
printf '\t@.venv/bin/python3 -m unittest\n' >> "$make_python/ui/Makefile"
expect_rejected "$make_python" "Python invoked by a hosted UI Makefile"

make_minus="$TMP/make-minus"
make_fixture "$make_minus"
printf '\t-python3 -m unittest\n' >> "$make_minus/tools/pascal/Makefile"
expect_rejected "$make_minus" "Python behind Make ignore-error prefix"

make_plus="$TMP/make-plus"
make_fixture "$make_plus"
printf '\t+gawk "END { print NR }" sample\n' >> "$make_plus/ui/Makefile"
expect_rejected "$make_plus" "AWK behind Make recursive prefix"

root_make_clean="$TMP/root-make-clean"
make_fixture "$root_make_clean"
{
  printf '%s\n' 'unrelated:'
  printf '\t%s\n' 'python3 -m unittest'
  printf '%s\n' 'check-ui-net:'
  printf '\t%s\n' 'fpc -iV'
} > "$root_make_clean/Makefile"
WSM_RUNNER_GUARD_ROOT="$root_make_clean" bash "$ROOT/scripts/check-runner-runtime.sh" >"$TMP/output"
grep -q 'RUNNER-RUNTIME-PASS' "$TMP/output"
printf 'OK: ignores non-hosted Makefile targets\n'

root_make_awk="$TMP/root-make-awk"
make_fixture "$root_make_awk"
{
  printf '%s\n' 'unrelated:'
  printf '\t%s\n' 'fpc -iV'
  printf '%s\n' 'check-ui-net:'
  printf '\t%s\n' '@awk "END { print NR }" sample'
} > "$root_make_awk/Makefile"
expect_rejected "$root_make_awk" "AWK in the hosted root Makefile target"


icon_python="$TMP/icon-python"
make_fixture "$icon_python"
printf '%s\n' 'python3 -V' >> "$icon_python/scripts/test-icon-generator-cli.sh"
expect_rejected "$icon_python" "Python icon-generator helper command"

icon_awk="$TMP/icon-awk"
make_fixture "$icon_awk"
printf '%s\n' 'awk "END { print NR }" sample' >> "$icon_awk/scripts/test-icon-generator-cli.sh"
expect_rejected "$icon_awk" "AWK icon-generator helper command"

nix32_python="$TMP/nix32-python"
make_fixture "$nix32_python"
printf '%s\n' 'py''thon3 -V' >> "$nix32_python/tests/test-bazar-nix-base32.sh"
expect_rejected "$nix32_python" "forbidden runtime in Bazar Nix32 helper"

nix32_awk="$TMP/nix32-awk"
make_fixture "$nix32_awk"
printf '%s\n' 'a''wk "END { print NR }" sample' >> "$nix32_awk/tests/test-bazar-nix-base32.sh"
expect_rejected "$nix32_awk" "forbidden runtime in Bazar Nix32 helper"

printf 'RUNNER-GUARD-SELFTEST-PASS\n'
