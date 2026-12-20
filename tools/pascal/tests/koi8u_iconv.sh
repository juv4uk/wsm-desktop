#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звірка нашого перекодувача KOI8-U з незалежною реалізацією glibc (iconv).
# Наш інструмент таблиці не тримає: він бере штатний пакет FPC (cpkoi8_u,
# кодова сторінка 21866), тому цей тест перевіряє саме те, що FPC-пакет і
# glibc дають однакові байти - і що межа fail-closed справді відмовляє.
#
# Використання: koi8u_iconv.sh ШЛЯХ_ДО_koi8u-iconv
set -eu

tool=${1:-}
[ -n "$tool" ] && [ -x "$tool" ] || { echo "SKIP: немає зібраного koi8u-iconv ($tool)"; exit 0; }
command -v iconv >/dev/null 2>&1 || { echo "SKIP: немає iconv"; exit 0; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checks=0

fail() { echo "FAIL: $*"; exit 1; }

# 1. Український текст: повна українська абетка й ASCII.
printf 'Привіт, Вишне!\nҐанок Європа Їжак Юлія Явір\nабвгдеєжзиіїйклмнопрстуфхцчшщьюя\n' > "$work/uk.txt"

iconv -f UTF-8 -t KOI8-U "$work/uk.txt" > "$work/uk.iconv.k8u" || fail "iconv не перекодував"
"$tool" --to-koi8u "$work/uk.txt" "$work/uk.ours.k8u" || fail "інструмент не перекодував у KOI8-U"
cmp -s "$work/uk.iconv.k8u" "$work/uk.ours.k8u" || fail "KOI8-U байти різні: наш інструмент і glibc iconv"
checks=$((checks + 1))

"$tool" --to-utf8 "$work/uk.ours.k8u" "$work/uk.back.txt" || fail "інструмент не перекодував назад"
cmp -s "$work/uk.txt" "$work/uk.back.txt" || fail "зворотне перетворення не дало вихідного тексту"
checks=$((checks + 1))

# 2. Усі 256 байтів: повна таблиця, не вибірка.
i=1
: > "$work/all.k8u"
while [ "$i" -lt 256 ]; do
  printf "$(printf '\\%03o' "$i")" >> "$work/all.k8u"
  i=$((i + 1))
done
iconv -f KOI8-U -t UTF-8 "$work/all.k8u" > "$work/all.iconv.utf8" || fail "iconv не знає якийсь байт KOI8-U"
"$tool" --to-utf8 "$work/all.k8u" "$work/all.ours.utf8" || fail "наш інструмент відмовив на повній таблиці"
cmp -s "$work/all.iconv.utf8" "$work/all.ours.utf8" || fail "усі 256 байтів: UTF-8 різний"
checks=$((checks + 1))

"$tool" --to-koi8u "$work/all.ours.utf8" "$work/all.back.k8u" || fail "повна таблиця не перекодувалася назад"
cmp -s "$work/all.k8u" "$work/all.back.k8u" || fail "усі 256 байтів: зворотне перетворення різне"
checks=$((checks + 1))

# 3. Fail-closed: символ, якого в KOI8-U немає (знак євро), мусить дати код 2
#    і не створити вихідний файл.
printf 'Ціна: 5 \342\202\254\n' > "$work/euro.txt"
set +e
"$tool" --to-koi8u "$work/euro.txt" "$work/euro.k8u" 2>"$work/euro.err"
status=$?
set -e
[ "$status" -eq 2 ] || fail "знак євро не представимо в KOI8-U: очікували код 2, маємо $status"
[ ! -e "$work/euro.k8u" ] || fail "після відмови лишився вихідний файл"
grep -q 'KOI8-U' "$work/euro.err" || fail "відмова без пояснення"
checks=$((checks + 1))

echo "KOI8-U iconv: $checks перевірок, 0 збоїв"
