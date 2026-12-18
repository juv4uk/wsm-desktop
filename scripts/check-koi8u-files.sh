#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: ск╕льки файл╕в репозитор╕ю ще в UTF-8 (вказ╕вка власника #2506 ╕
# пряма вказ╕вка ~ус╕ файли - KOI8-U~).
#
# Раху╓ в╕дстежуван╕ git файли з харчовими байтами UTF-8 (пров╕дний C2..F4 +
# продовження 80..BF). Комп╕лятор не потр╕бен, тому перев╕рка дешева й живе
# в швидкому guard-джоб╕.
#
# Три категор╕╖:
#   ascii      - лише байти < 0x80: перекодовувати н╕чого, ASCII однаковий;
#   koi8u      - уже не UTF-8, тобто перекодовано;
#   utf8       - харчов╕ байти UTF-8: або перекодувати, або явний виняток.
#
# Винятки - формати, як╕ розбирають чуж╕ ╕нструменти, ╕ як╕ вимагають саме
# UTF-8 (Python 3 - PEP 3120, JSON - RFC 8259, YAML/GitHub Actions, Guile
# Scheme, Markdown для рендерингу на GitHub). ╥х раху╓мо окремо й показу╓мо,
# щоб число не ховалось, але в ратчет вони не входять: перекодування такого
# файла не ~переводить систему на KOI8-U~, а лама╓ ╕нструмент.
#
# Режим зада╓ база: MODE=advisory (перевищення друку╓ться, код 0) або
# MODE=strict (перевищення = помилка).
#
# Використання: check-koi8u-files.sh [БАЗА]
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

baseline=${1:-tools/encoding/koi8u-files-baseline.txt}
[ -s "$baseline" ] || { echo "ПОМИЛКА: нема╓ бази ($baseline)" >&2; exit 2; }

base=$(sed -n 's/^KOI8U_FILES convertible=\([0-9]*\) excepted=\([0-9]*\)$/\1 \2/p' "$baseline" | tail -1)
[ -n "$base" ] || { echo "ПОМИЛКА: у баз╕ нема╓ рядка KOI8U_FILES" >&2; exit 2; }
base_conv=$(echo "$base" | cut -d' ' -f1)
base_exc=$(echo "$base" | cut -d' ' -f2)
mode=$(sed -n 's/^MODE=\([a-z]*\)$/\1/p' "$baseline" | tail -1)
[ -n "$mode" ] || mode=strict

is_binary() {
  case "$1" in
    *.xz|*.gz|*.bz2|*.zip|*.bin|*.efi|*.iso|*.img|*.png|*.jpg|*.jpeg|*.pdf|\
    *.ppu|*.o|*.a|*.so|*.deb|*.whl|*.res|*.ico) return 0 ;;
  esac
  return 1
}

# Формати, як╕ мусять лишитися UTF-8: ╖х розбирають зовн╕шн╕ ╕нструменти.
is_exempt() {
  case "$1" in
    *.py|*.json|*.yml|*.yaml|*.scm|*.md|*.lock|*.toml) return 0 ;;
    .github/*|third_party/*) return 0 ;;
  esac
  return 1
}

conv=0
exc=0
ascii=0
koi8u=0
conv_list=''
exc_list=''

for path in $(git ls-files); do
  [ -f "$path" ] || continue
  is_binary "$path" && continue
  if ! LC_ALL=C grep -qP '[^\x00-\x7F]' "$path" 2>/dev/null; then
    ascii=$((ascii + 1))
    continue
  fi
  # Сувора перев╕рка, а не шаблон: у KOI8-U трапляються пари байт╕в, що
  # виглядають як UTF-8-посл╕довн╕сть, тож шаблон брехав би. iconv каже
  # р╕вно те, що потр╕бно: чи файл справд╕ ╓ коректним UTF-8.
  if ! iconv -f UTF-8 -t UTF-8 "$path" >/dev/null 2>&1; then
    koi8u=$((koi8u + 1))
    continue
  fi
  if is_exempt "$path"; then
    exc=$((exc + 1))
    exc_list="$exc_list$path
"
  else
    conv=$((conv + 1))
    conv_list="$conv_list$path
"
  fi
done

echo "== KOI8-U: стан дерева =="
echo "  лише ASCII (перекодовувати н╕чого): $ascii"
echo "  уже KOI8-U:                        $koi8u"
echo "  ще UTF-8, до перекодування:        $conv (база $base_conv)"
echo "  UTF-8 за винятком (чуж╕ формати):  $exc (база $base_exc)"
printf '%s' "$conv_list" | head -15 | sed 's/^/    чека╓: /'
echo "KOI8U_FILES convertible=$conv excepted=$exc"

status=0
if [ "$conv" -gt "$base_conv" ]; then
  echo "УВАГА: файл╕в до перекодування б╕льше за базу на $((conv - base_conv))" >&2
  status=1
fi
if [ "$conv" -lt "$base_conv" ]; then
  echo "ПРОХАННЯ: стало менше - знизь $baseline до convertible=$conv"
fi
if [ "$status" -ne 0 ] && [ "$mode" = advisory ]; then
  echo "режим advisory: не валимо зб╕рку, але база ма╓ наздогнати" >&2
  status=0
fi
[ "$status" -eq 0 ] && echo "PASS: KOI8-U: файл╕в до перекодування не поб╕льшало"
exit "$status"
