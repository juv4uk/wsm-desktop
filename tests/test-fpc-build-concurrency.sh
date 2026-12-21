#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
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
