#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодування джерел Вишн╕ з UTF-8 у стандартний KOI8-U (RFC 2319,
# IANA MIBenum 2088, CP21866) через iconv - перев╕рену системну
# реал╕зац╕ю. Власних таблиць тут нема╓: таблиця живе в codec (#2507).
#
# Використання:
#   koi8u-convert.sh --check  ФАЙЛ...   лише зв╕т, н╕чого не пише
#   koi8u-convert.sh --write  ФАЙЛ...   перекодову╓ на м╕сц╕
#   koi8u-convert.sh --report ТЕКА...   ск╕льки файл╕в ╕ байт╕в зм╕ниться
#
# Директива кодування: за замовчуванням прибира╓ться, бо FPC 3.2.2 не зна╓
# `codepage koi8u` (перев╕рено: Unknown codepage). Джерело тод╕ чита╓ться
# як сир╕ байти, а це р╕вно те, що потр╕бно для KOI8-U. З --with-directive
# директива ставиться, коли в FPC з'явиться в╕дпов╕дна кодова таблиця.
set -eu

mode=${1:-}
[ -n "$mode" ] || { echo "ПОМИЛКА: потр╕бен режим --check, --write або --report" >&2; exit 2; }
shift || true

with_directive=0
translit=0
if [ "${1:-}" = "--transliterate" ]; then
  translit=1
  shift
fi
if [ "${1:-}" = "--with-directive" ]; then
  with_directive=1
  shift
fi

[ "$#" -gt 0 ] || { echo "ПОМИЛКА: нема╓ файл╕в" >&2; exit 2; }

command -v iconv >/dev/null 2>&1 || { echo "ПОМИЛКА: нема╓ iconv" >&2; exit 2; }

# Символи, яких нема╓ в KOI8-U: в╕дпов╕дники за вказ╕вкою власника
# "вс╕ файли мають бути KOI8-U". Це НЕ частина стандарту - це домовлена
# зам╕на, тому вона застосову╓ться лише з --transliterate ╕ друку╓ться в
# зв╕т╕, щоб було видно, що саме зм╕нено в текст╕.
transliterate_file() {
  # Апостроф у код╕ Pascal несе сенс: ' усередин╕ л╕терала закрива╓ рядок.
  # Тому в .pas/.lpr/.inc в╕н ста╓ парою '', а в текстах - одним '.
  case $2 in
    *.pas|*.lpr|*.inc) apo="''" ;;
    *) apo="'" ;;
  esac
  sed -i \
    -e 's/-/-/g' -e 's/-/-/g' -e 's/-/-/g' \
    -e 's/"/"/g' -e 's/"/"/g' -e 's/"/"/g' -e 's/"/"/g' \
    -e "s/'/$apo/g" -e "s/'/$apo/g" -e "s/'/$apo/g" \
    -e 's/.../.../g' -e 's/x/x/g' -e 's/÷/\//g' \
    -e 's/->/->/g' -e 's/<-/<-/g' -e 's/<->/<->/g' \
    -e 's/>/>/g' -e 's/>/>/g' -e 's/</</g' -e 's/</</g' \
    -e 's/*/*/g' -e 's/*/*/g' -e 's/N/N/g' \
    -e 's/ / /g' -e 's/ / /g' -e 's/\t/ /g' \
    "$1"
}

# Чи це UTF-8: перев╕ря╓мо саме вал╕дн╕сть UTF-8, а не представн╕сть у
# KOI8-U. Це р╕зн╕ реч╕: "-" чи "'" ╓ вал╕дним UTF-8, але в╕дсутн╕ в
# KOI8-U, ╕ мовчазне "уже KOI8-U" тут було б неправдою.
is_utf8() {
  iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1
}

# Чи все з файлу представимо в KOI8-U.
is_representable() {
  iconv -f UTF-8 -t KOI8-U "$1" >/dev/null 2>&1
}

# Те саме, але п╕сля домовлених зам╕н (--transliterate).
translit_representable() {
  tmp=$(mktemp)
  cp "$1" "$tmp"
  transliterate_file "$tmp" "$1" "$1"
  if iconv -f UTF-8 -t KOI8-U "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"
    return 0
  fi
  rm -f "$tmp"
  return 1
}

has_non_ascii() {
  LC_ALL=C grep -q '[^ -~	]' "$1" 2>/dev/null
}

convert_one() {
  file=$1
  work=$(mktemp)
  if ! is_utf8 "$file"; then
    rm -f "$work"
    echo "UNCLASSIFIED: $file - не UTF-8; кодування не визначене"
    return 2
  fi
  src_file=$file
  if [ "$translit" = 1 ]; then
    src_file=$work.src
    cp "$file" "$src_file"
    transliterate_file "$src_file" "$file" "$file"
    if ! iconv -f UTF-8 -t KOI8-U "$src_file" > "$work" 2>/dev/null; then
      rm -f "$work" "$src_file"
      echo "UNREPRESENTABLE: $file - лишились символи поза таблицею нав╕ть п╕сля зам╕н"
      return 3
    fi
    src_file=$work.src
  fi
  if ! iconv -f UTF-8 -t KOI8-U "$src_file" > "$work"; then
    rm -f "$work" "$src_file"
    echo "UNREPRESENTABLE: $file - ╓ символи, яких нема╓ в KOI8-U"
    return 3
  fi
  # Зворотний перех╕д мусить дати т╕ сам╕ байти: ╕накше таблиця не кругова.
  if ! iconv -f KOI8-U -t UTF-8 "$work" | cmp -s - "$src_file"; then
    rm -f "$work"
    echo "FAIL: $file - зворотне перекодування не зб╕га╓ться"
    return 1
  fi
  if [ "$with_directive" = 1 ]; then
    sed -i 's/{\$codepage [Uu][Tt][Ff]8}/{$codepage koi8u}/g' "$work"
  else
    sed -i 's/{\$codepage [Uu][Tt][Ff]8}//g; s/{\$codepage koi8u}//g' "$work"
  fi
  # FPC не зна╓ KOI8-U як кодову стор╕нку джерела: кирилиця всередин╕
  # рядкових л╕терал╕в мусить стати байтовими escapes. Робить це
  # власний Pascal-╕нструмент (без python/awk, так вимага╓ guard).
  case $file in
    *.pas|*.lpr|*.inc)
      here=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
      esc_tool=${KOI8U_LITERALS:-$here/koi8u_literals}
      if [ ! -x "$esc_tool" ] && command -v "${FPC:-fpc}" >/dev/null 2>&1; then
        "${FPC:-fpc}" -Mobjfpc -Sh -FU"$(mktemp -d)" -o"$esc_tool" \
          "$here/koi8u_literals.pas" >/dev/null 2>&1 || true
      fi
      if [ -x "$esc_tool" ]; then
        if "$esc_tool" "$work" >/dev/null 2>&1; then
          mv "$work.esc" "$work"
        fi
      else
        echo "УВАГА: нема╓ $esc_tool - л╕терали лишились сирими" >&2
      fi
      ;;
  esac
  case $mode in
    --write) mv "$work" "$file"; echo "OK: $file" ;;
    *) rm -f "$work"; echo "CHECK: $file - перекоду╓ться" ;;
  esac
  return 0
}

total=0
changed=0
skipped=0
failed=0
unrep=0
for target in "$@"; do
  if [ -d "$target" ]; then
    set -- "$@" # зберегти argv
    list=$(find "$target" -type f \( -name '*.pas' -o -name '*.lpr' -o -name '*.inc' -o -name '*.sh' -o -name '*.md' -o -name '*.txt' \) | sort)
  else
    list=$target
  fi
  for file in $list; do
    total=$((total + 1))
    if ! has_non_ascii "$file"; then
      continue
    fi
    if [ "$mode" = "--report" ]; then
      if ! is_utf8 "$file"; then
        skipped=$((skipped + 1))
        echo "UNCLASSIFIED: $file - не UTF-8; кодування не визначене"
      elif [ "$translit" = 1 ] && translit_representable "$file"; then
        changed=$((changed + 1))
      elif is_representable "$file"; then
        changed=$((changed + 1))
      else
        unrep=$((unrep + 1))
        echo "UNREPRESENTABLE: $file"
      fi
      continue
    fi
    rc=0
    convert_one "$file" || rc=$?
    case $rc in
      0) changed=$((changed + 1)) ;;
      2) skipped=$((skipped + 1)) ;;
      3) unrep=$((unrep + 1)) ;;
      *) failed=$((failed + 1)) ;;
    esac
  done
done

echo "KOI8U-CONVERT mode=$mode files=$total convertible=$changed unrepresentable=$unrep non_utf8_unclassified=$skipped failed=$failed directive=$with_directive"
[ "$failed" -eq 0 ]
