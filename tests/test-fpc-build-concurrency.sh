#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
# Захища╓ довгу FPC-зб╕рку в╕д скасування кожним наступним push.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/fpc-build.yml"

if [[ ! -s "$WORKFLOW" ]]; then
  echo "FPC_CONCURRENCY_FAIL: workflow missing" >&2
  exit 1
fi

concurrency="$(sed -n '/^concurrency:/,/^jobs:/p' "$WORKFLOW")"
if [[ -z "$concurrency" ]]; then
  echo "FPC_CONCURRENCY_FAIL: concurrency policy missing" >&2
  exit 1
fi

if ! grep -Eq '^[[:space:]]*group:.*github\.ref' <<< "$concurrency"; then
  echo "FPC_CONCURRENCY_FAIL: concurrency group must be scoped to the ref" >&2
  exit 1
fi

if ! grep -Fqx '  cancel-in-progress: false' <<< "$concurrency"; then
  echo "FPC_CONCURRENCY_FAIL: active builds must not be cancelled" >&2
  exit 1
fi

echo "FPC_CONCURRENCY_PASS: active build is preserved; newest pending run is queued"
