#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Семантичне порівняння ТЕКСТОВИХ файлів.
#
# Навіщо: побайтове cmp годиться для бінарних об'єктів (NAR, ISO, хеші), але
# для тексту воно каже лише "байти різні" - і мовчить про те, чи це різний
# ТЕКСТ, чи той самий текст у різному кодуванні. Правило репозиторію
# (docs/encoding/ENCODING-STANDARD.md): для тексту порівнювати семантично -
# декодувати за оголошеним кодуванням і звіряти послідовність код-пунктів.
#
# Тут обидва боки декодуються в UTF-8 тим кодуванням, яке задано прапорцем,
# після чого порівнюються РЯДКИ. Якщо різниця є, друкується перший рядок,
# у якому вони розійшлися, - з поясненням, а не просто "differ: byte N".
#
# Використання:
#   sh scripts/compare-text.sh [--encoding КОДУВАННЯ] ФАЙЛ1 ФАЙЛ2
#
# Кодування типово KOI8-U: це рідне кодування текстів WSM.
set -eu
LC_ALL=C; export LC_ALL

encoding=KOI8-U
if [ "${1:-}" = "--encoding" ]; then
  encoding=${2:?немає назви кодування}
  shift 2
fi

[ "$#" -eq 2 ] || { echo "Використання: compare-text.sh [--encoding КОД] ФАЙЛ1 ФАЙЛ2" >&2; exit 2; }

left=$1
right=$2
for f in "$left" "$right"; do
  [ -f "$f" ] || { echo "немає файла: $f" >&2; exit 2; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Декодуємо обидва боки в UTF-8. Якщо бік не читається оголошеним кодуванням -
# це помилка вхідних даних, а не "текст різний": кажемо про це прямо.
for pair in "left:$left" "right:$right"; do
  side=${pair%%:*}
  file=${pair#*:}
  if ! iconv -f "$encoding" -t UTF-8 "$file" > "$work/$side.txt" 2>"$work/$side.err"; then
    echo "НЕ ЧИТАЄТЬСЯ як $encoding: $file" >&2
    sed -n '1,2p' "$work/$side.err" >&2
    exit 2
  fi
done

if cmp -s "$work/left.txt" "$work/right.txt"; then
  echo "ТЕКСТ ОДНАКОВИЙ ($encoding, код-пункти збігаються)"
  exit 0
fi

# Текст різний. Показуємо ПЕРШИЙ рядок, де вони розійшлися, і що саме в ньому.
line=$(diff "$work/left.txt" "$work/right.txt" | sed -n '2p')
echo "ТЕКСТ РІЗНИЙ ($encoding): перший розбіжний рядок:" >&2
diff "$work/left.txt" "$work/right.txt" | sed -n '1,8p' >&2
exit 1
