#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Семантичне пор╕вняння ТЕКСТОВИХ файл╕в.
#
# Нав╕що: побайтове cmp годиться для б╕нарних об'╓кт╕в (NAR, ISO, хеш╕), але
# для тексту воно каже лише "байти р╕зн╕" - ╕ мовчить про те, чи це р╕зний
# ТЕКСТ, чи той самий текст у р╕зному кодуванн╕. Правило репозитор╕ю
# (docs/encoding/ENCODING-STANDARD.md): для тексту пор╕внювати семантично -
# декодувати за оголошеним кодуванням ╕ зв╕ряти посл╕довн╕сть код-пункт╕в.
#
# Тут обидва боки декодуються в UTF-8 тим кодуванням, яке задано прапорцем,
# п╕сля чого пор╕внюються РЯДКИ. Якщо р╕зниця ╓, друку╓ться перший рядок,
# у якому вони роз╕йшлися, - з поясненням, а не просто "differ: byte N".
#
# Використання:
#   sh scripts/compare-text.sh [--encoding КОДУВАННЯ] ФАЙЛ1 ФАЙЛ2
#
# Кодування типово KOI8-U: це р╕дне кодування текст╕в WSM.
set -eu
LC_ALL=C; export LC_ALL

encoding=KOI8-U
if [ "${1:-}" = "--encoding" ]; then
  encoding=${2:?нема╓ назви кодування}
  shift 2
fi

[ "$#" -eq 2 ] || { echo "Використання: compare-text.sh [--encoding КОД] ФАЙЛ1 ФАЙЛ2" >&2; exit 2; }

left=$1
right=$2
for f in "$left" "$right"; do
  [ -f "$f" ] || { echo "нема╓ файла: $f" >&2; exit 2; }
done

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Декоду╓мо обидва боки в UTF-8. Якщо б╕к не чита╓ться оголошеним кодуванням -
# це помилка вх╕дних даних, а не "текст р╕зний": кажемо про це прямо.
for pair in "left:$left" "right:$right"; do
  side=${pair%%:*}
  file=${pair#*:}
  if ! iconv -f "$encoding" -t UTF-8 "$file" > "$work/$side.txt" 2>"$work/$side.err"; then
    echo "НЕ ЧИТА╢ТЬСЯ як $encoding: $file" >&2
    sed -n '1,2p' "$work/$side.err" >&2
    exit 2
  fi
done

if cmp -s "$work/left.txt" "$work/right.txt"; then
  echo "ТЕКСТ ОДНАКОВИЙ ($encoding, код-пункти зб╕гаються)"
  exit 0
fi

# Текст р╕зний. Показу╓мо ПЕРШИЙ рядок, де вони роз╕йшлися, ╕ що саме в ньому.
line=$(diff "$work/left.txt" "$work/right.txt" | sed -n '2p')
echo "ТЕКСТ Р╤ЗНИЙ ($encoding): перший розб╕жний рядок:" >&2
diff "$work/left.txt" "$work/right.txt" | sed -n '1,8p' >&2
exit 1
