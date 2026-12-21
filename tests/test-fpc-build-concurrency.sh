#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Захищає довгу FPC-збірку від скасування кожним наступним push.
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
