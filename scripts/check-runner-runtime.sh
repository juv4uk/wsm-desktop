#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Захищає hosted runners від повернення мовних runtime-залежностей.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

failures=0

check_file() {
  local file="$1"
  local line number=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    number=$((number + 1))
    [[ "$line" =~ ^[[:space:]]*# ]] && continue

    if [[ "$line" == *"actions/setup-python@"* ]]; then
      printf 'RUNNER-RUNTIME-FAIL %s:%s: setup-python action\n' "$file" "$number" >&2
      failures=$((failures + 1))
      continue
    fi

    if [[ "$line" =~ (^|[[:space:];|&])((/[^[:space:]]*/)?(python([0-9]+(\.[0-9]+)?)?|pypy3?|awk|gawk|mawk))([[:space:]]|$) ]]; then
      printf 'RUNNER-RUNTIME-FAIL %s:%s: forbidden executable %s\n' \
        "$file" "$number" "${BASH_REMATCH[2]}" >&2
      failures=$((failures + 1))
    fi
  done < "$file"
}

for file in .github/workflows/*.yml .github/workflows/*.yaml; do
  [[ -f "$file" ]] || continue
  check_file "$file"
done

# The WASI witness is called by the FPC runner; keep its helper native too.
check_file scripts/wasi-smoke.sh

if (( failures > 0 )); then
  printf 'RUNNER-RUNTIME-FAIL total=%s\n' "$failures" >&2
  exit 1
fi

echo 'RUNNER-RUNTIME-PASS workflows=FPC+Bazar runtime=FPC+Bash'
