#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Захищає hosted runners від повернення мовних runtime-залежностей.
set -euo pipefail

ROOT="${WSM_RUNNER_GUARD_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$ROOT"

failures=0

check_file() {
  local file="$1"
  local line scan_line number=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    number=$((number + 1))
    [[ "$line" =~ ^[[:space:]]*# ]] && continue

    if [[ "$line" == *"actions/setup-python@"* ]]; then
      printf 'RUNNER-RUNTIME-FAIL %s:%s: setup-python action\n' "$file" "$number" >&2
      failures=$((failures + 1))
      continue
    fi

    scan_line="$line"
    case "$file" in
      Makefile|*/Makefile)
        # GNU Make recipes may prefix commands with @ (silent), - (ignore
        # failure), or + (recursive make). Strip only those leading markers.
        if [[ "$scan_line" =~ ^([[:space:]]*)[@+-]+(.*)$ ]]; then
          scan_line="\${BASH_REMATCH[1]}\${BASH_REMATCH[2]}"
        fi
        ;;
    esac

    if [[ "$scan_line" =~ (^|[[:space:];|&()@])(([^[:space:];|&()@]*/)?(python([0-9]+(\.[0-9]+)?)?|pypy3?|pip([0-9]+)?|awk|gawk|mawk|nawk|goawk))([[:space:];|&()@]|$) ]]; then
      printf 'RUNNER-RUNTIME-FAIL %s:%s: forbidden executable %s\n' \
        "$file" "$number" "\${BASH_REMATCH[2]}" >&2
      failures=$((failures + 1))
    fi
  done < "$file"
}
for file in .github/workflows/*.yml .github/workflows/*.yaml; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Scan the shell helpers actually invoked by hosted workflows, not just YAML.
for file in \
  .github/actions/fpc/action.yml \
  kernel/build-uefi-image.sh \
  kernel/fetch-bootloader.sh \
  kernel/run-qemu.sh \
  scripts/build-bazar-cache.sh \
  scripts/build-fpc-package.sh \
  scripts/check-channel-auth.sh \
  scripts/check-python-budget.sh \
  scripts/desktop_profile_hash.sh \
  scripts/install-fpc-package.sh \
  scripts/wasi-smoke.sh \
  tests/test-channel-auth.sh \
  tests/test_fpc_package_installer.sh \
  tests/test-wasi-smoke.sh \
  tests/test-wsm-hwcheck-json.sh; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# Hosted workflows invoke these Makefiles directly. Their recipes are part of
# the runner command graph and must obey the same runtime boundary.
for file in tools/pascal/Makefile ui/Makefile; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
