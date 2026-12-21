#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звіт компілює всі файли теки в ОДНОМУ процесі. Таблиця підпрограм між
# викликами GenerateElfModules не чиститься, тож слот, який попередній файл
# лишив вкладеним (рівень 1), не можна читати як рівень forward-оголошення
# наступного файлу: виклик підпрограми верхнього рівня йшов у гілку
# статичної ланки й відмовляв ceUnsupported там, де FPC приймає.
#
# Пара фікстур навмисна. 01_nested_scope.pas кладе в слот 1 запис рівня 1;
# 02_forward_above.pas читає слот 1 раніше, ніж його заповнить прохід тіл.
# Окремо кожен файл збирається й без виправлення - стіна саме в тому, що
# звіт робить це одним процесом. Тому перевірка тут одна: обидва файли
# мусять дістати образ у спільному прогоні.
#
# Вжиток: report_repeat.sh <kistochka-kernel-report> <тека фікстур>
set -eu
LC_ALL=C; export LC_ALL

report=$1
dir=$2

[ -x "$report" ] || {
  echo "REPORT-REPEAT-FAIL: немає звіту: $report" >&2
  exit 1
}
[ -d "$dir" ] || {
  echo "REPORT-REPEAT-FAIL: немає теки фікстур: $dir" >&2
  exit 1
}

count=$(ls "$dir"/*.pas 2>/dev/null | wc -l | tr -d ' ')
[ "$count" -ge 2 ] || {
  echo "REPORT-REPEAT-FAIL: у $dir менше двох фікстур" >&2
  exit 1
}

out=$(mktemp)
trap 'rm -f "$out"' EXIT

# Нижня межа звіту - рівно розмір пари: будь-яка відмова валить і сам звіт.
if ! KISTOCHKA_COVERAGE_MIN_PARSE=$count KISTOCHKA_COVERAGE_MIN_CODEGEN=$count \
    "$report" "$dir" >"$out" 2>&1; then
  cat "$out" >&2
  echo 'REPORT-REPEAT-FAIL: звіт не дав образу кожному файлу пари' >&2
  exit 1
fi

for name in 01_nested_scope.pas 02_forward_above.pas; do
  if ! grep -F "  codegen PASS    $name" "$out" >/dev/null; then
    cat "$out" >&2
    echo "REPORT-REPEAT-FAIL: $name не дістав образу в спільному прогоні" >&2
    exit 1
  fi
done

echo "PASS: повторний прогін звіту не тягне стан підпрограм із попереднього файлу"
