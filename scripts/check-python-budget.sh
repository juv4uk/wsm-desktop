#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кількість відстежуваних *.py лише зменшується.
# Нового Python не додаємо. Видалив файл: зменш число в tools/python-budget.txt.
set -eu

budget=$(cat tools/python-budget.txt)
case "$budget" in
  ''|*[!0-9]*)
    echo "python budget must be a non-negative integer" >&2
    exit 2
    ;;
esac

count=$(git ls-files '*.py' | wc -l | tr -d ' ')
echo "Python-файлів: $count, бюджет: $budget"
if [ "$count" -gt "$budget" ]; then
  echo "::error::Python-файлів більше за бюджет ($count > $budget)." >&2
  exit 1
fi
if [ "$count" -lt "$budget" ]; then
  echo "::error::Фактичну кількість Python-файлів зменшено до $count; онови tools/python-budget.txt у цьому PR." >&2
  exit 1
fi
