#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожне джерело Pascal, у якому є не-ASCII байти, мусить САМЕ СКАЗАТИ,
# з яким кодуванням ми працюємо: {\$codepage KOI8U} (або {\$codepage UTF8}
# для навмисних UTF-8-островів).
#
# Навіщо: коли кодування визначають здогадом, кожен новий інструмент,
# агент і компілятор вигадує своє - і перекодування доводиться повторювати.
# Директива в файлі - це єдине місце, де відповідь записана явно.
#
# .inc НЕ перевіряємо: включення успадковує кодування хоста, і директива
# всередині нього перебила б режим файла, що його включає (серед хостів є
# навмисні UTF-8-острови).
#
# Перевірка детермінована, файлів не змінює, залежностей не потребує.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

missing=0
checked=0
for f in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$f" ] || continue
  grep -q '[^ -~	]' "$f" 2>/dev/null || continue
  checked=$((checked + 1))
  grep -q '{\$[Cc][Oo][Dd][Ee][Pp][Aa][Gg][Ee]' "$f" || {
    echo "БЕЗ ДИРЕКТИВИ КОДУВАННЯ: $f"
    missing=$((missing + 1))
  }
done

if [ "$missing" -gt 0 ]; then
  echo "CODEPAGE-DECLARED-FAIL: $missing з $checked джерел не кажуть своє кодування" >&2
  echo "Додай у файл {\$codepage KOI8U} (або {\$codepage UTF8}, якщо це навмисний UTF-8-острів)." >&2
  exit 1
fi
echo "CODEPAGE-DECLARED-PASS: $checked джерел із не-ASCII, кожне каже своє кодування"
