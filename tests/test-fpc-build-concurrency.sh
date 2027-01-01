#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Забороняє concurrency-групи GitHub Actions: навіть за cancel-in-progress: false
# GitHub скасовує попередній pending-запуск, коли в групу надходить новий.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOWS="$ROOT/.github/workflows"

if [[ ! -d "$WORKFLOWS" ]]; then
  echo "FPC_CONCURRENCY_FAIL: workflow directory missing" >&2
  exit 1
fi

if grep -nHE '^[[:space:]]*concurrency:|^[[:space:]]*cancel-in-progress:' "$WORKFLOWS"/*.yml; then
  echo "FPC_CONCURRENCY_FAIL: workflow concurrency can cancel pending runs" >&2
  exit 1
fi

echo "FPC_CONCURRENCY_PASS: no workflow concurrency group can cancel or replace a run"
