#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
# Бюджет Python: к╕льк╕сть *.py у репозитор╕╖ лише зменшу╓ться (р╕шення власника:
# 'починай видаляти п╕тон з проекту'; ╕нсталятор ╕ системне лише на FPC).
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
