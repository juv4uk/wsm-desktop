#!/bin/sh
# Байти, а не локаль: збіги рахуються однаково на будь-якій машині.
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Бюджет Python: кількість *.py у репозиторії лише зменшується (рішення власника:
# "починай видаляти пітон з проекту"; інсталятор і системне лише на FPC).
# Нового Python не додаємо. Видалив файл: зменш число в tools/python-budget.txt.
set -eu
budget=$(cat tools/python-budget.txt)
count=$(git ls-files '*.py' | wc -l | tr -d ' ')
echo "Python-файлів: $count, бюджет: $budget"
if [ "$count" -gt "$budget" ]; then
  echo "::error::Python-файлів стало більше за бюджет ($count > $budget). Пиши на FPC (tools/pascal) або shell."
  exit 1
fi
if [ "$count" -lt "$budget" ]; then
  echo "::notice::Python вдалося зменшити ($count < $budget): запиши $count у tools/python-budget.txt"
fi
