#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Зв╕рка нашого перекодувача KOI8-U з незалежною реал╕зац╕╓ю glibc (iconv).
# Наш ╕нструмент таблиц╕ не трима╓: в╕н бере штатний пакет FPC (cpkoi8_u,
# кодова стор╕нка 21866), тому цей тест перев╕ря╓ саме те, що FPC-пакет ╕
# glibc дають однаков╕ байти - ╕ що межа fail-closed справд╕ в╕дмовля╓.
#
# Використання: koi8u_iconv.sh ШЛЯХ_ДО_koi8u-iconv
set -eu

tool=${1:-}
[ -n "$tool" ] && [ -x "$tool" ] || { echo "SKIP: нема╓ з╕браного koi8u-iconv ($tool)"; exit 0; }
command -v iconv >/dev/null 2>&1 || { echo "SKIP: нема╓ iconv"; exit 0; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
checks=0

fail() { echo "FAIL: $*"; exit 1; }

# 1. Укра╖нський текст: повна укра╖нська абетка й ASCII.
printf 'Прив╕т, Вишне!\n╫анок ╢вропа ╥жак Юл╕я Яв╕р\nабвгде╓жзи╕╖йклмнопрстуфхцчшщьюя\n' > "$work/uk.txt"

iconv -f UTF-8 -t KOI8-U "$work/uk.txt" > "$work/uk.iconv.k8u" || fail "iconv не перекодував"
"$tool" --to-koi8u "$work/uk.txt" "$work/uk.ours.k8u" || fail "╕нструмент не перекодував у KOI8-U"
cmp -s "$work/uk.iconv.k8u" "$work/uk.ours.k8u" || fail "KOI8-U байти р╕зн╕: наш ╕нструмент ╕ glibc iconv"
checks=$((checks + 1))

"$tool" --to-utf8 "$work/uk.ours.k8u" "$work/uk.back.txt" || fail "╕нструмент не перекодував назад"
cmp -s "$work/uk.txt" "$work/uk.back.txt" || fail "зворотне перетворення не дало вих╕дного тексту"
checks=$((checks + 1))

# 2. Ус╕ 256 байт╕в: повна таблиця, не виб╕рка.
i=1
: > "$work/all.k8u"
while [ "$i" -lt 256 ]; do
  printf "$(printf '\\%03o' "$i")" >> "$work/all.k8u"
  i=$((i + 1))
done
iconv -f KOI8-U -t UTF-8 "$work/all.k8u" > "$work/all.iconv.utf8" || fail "iconv не зна╓ якийсь байт KOI8-U"
"$tool" --to-utf8 "$work/all.k8u" "$work/all.ours.utf8" || fail "наш ╕нструмент в╕дмовив на повн╕й таблиц╕"
cmp -s "$work/all.iconv.utf8" "$work/all.ours.utf8" || fail "ус╕ 256 байт╕в: UTF-8 р╕зний"
checks=$((checks + 1))

"$tool" --to-koi8u "$work/all.ours.utf8" "$work/all.back.k8u" || fail "повна таблиця не перекодувалася назад"
cmp -s "$work/all.k8u" "$work/all.back.k8u" || fail "ус╕ 256 байт╕в: зворотне перетворення р╕зне"
checks=$((checks + 1))

# 3. Fail-closed: символ, якого в KOI8-U нема╓ (знак ╓вро), мусить дати код 2
#    ╕ не створити вих╕дний файл.
printf 'Ц╕на: 5 \342\202\254\n' > "$work/euro.txt"
set +e
"$tool" --to-koi8u "$work/euro.txt" "$work/euro.k8u" 2>"$work/euro.err"
status=$?
set -e
[ "$status" -eq 2 ] || fail "знак ╓вро не представимо в KOI8-U: оч╕кували код 2, ма╓мо $status"
[ ! -e "$work/euro.k8u" ] || fail "п╕сля в╕дмови лишився вих╕дний файл"
grep -q 'KOI8-U' "$work/euro.err" || fail "в╕дмова без пояснення"
checks=$((checks + 1))

echo "KOI8-U iconv: $checks перев╕рок, 0 збо╖в"
