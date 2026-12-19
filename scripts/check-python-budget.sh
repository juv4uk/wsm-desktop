#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Бюджет Python: к╕льк╕сть *.py у репозитор╕╖ лише зменшу╓ться (р╕шення власника:
# "починай видаляти п╕тон з проекту"; ╕нсталятор ╕ системне лише на FPC).
# Нового Python не дода╓мо. Видалив файл: зменш число в tools/python-budget.txt.
set -eu
budget=$(cat tools/python-budget.txt)
count=$(git ls-files '*.py' | wc -l | tr -d ' ')
echo "Python-файл╕в: $count, бюджет: $budget"
if [ "$count" -gt "$budget" ]; then
  echo "::error::Python-файл╕в стало б╕льше за бюджет ($count > $budget). Пиши на FPC (tools/pascal) або shell."
  exit 1
fi
if [ "$count" -lt "$budget" ]; then
  echo "::notice::Python вдалося зменшити ($count < $budget): запиши $count у tools/python-budget.txt"
fi
