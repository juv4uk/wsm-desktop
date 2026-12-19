#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодування джерел Вишні з UTF-8 у стандартний KOI8-U (RFC 2319,
# IANA MIBenum 2088, CP21866) через iconv — перевірену системну
# реалізацію. Власних таблиць тут немає: таблиця живе в codec (#2507).
#
# Використання:
#   koi8u-convert.sh --check  ФАЙЛ...   лише звіт, нічого не пише
#   koi8u-convert.sh --write  ФАЙЛ...   перекодовує на місці
#   koi8u-convert.sh --report ТЕКА...   скільки файлів і байтів зміниться
#
# Директива кодування: за замовчуванням прибирається, бо FPC 3.2.2 не знає
# `codepage koi8u` (перевірено: Unknown codepage). Джерело тоді читається
# як сирі байти, а це рівно те, що потрібно для KOI8-U. З --with-directive
# директива ставиться, коли в FPC з'явиться відповідна кодова таблиця.
set -eu

mode=${1:-}
[ -n "$mode" ] || { echo "ПОМИЛКА: потрібен режим --check, --write або --report" >&2; exit 2; }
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

[ "$#" -gt 0 ] || { echo "ПОМИЛКА: немає файлів" >&2; exit 2; }

command -v iconv >/dev/null 2>&1 || { echo "ПОМИЛКА: немає iconv" >&2; exit 2; }

# Символи, яких немає в KOI8-U: відповідники за вказівкою власника
# «всі файли мають бути KOI8-U». Це НЕ частина стандарту — це домовлена
# заміна, тому вона застосовується лише з --transliterate і друкується в
# звіті, щоб було видно, що саме змінено в тексті.
transliterate_file() {
  # Апостроф у коді Pascal несе сенс: ' усередині літерала закриває рядок.
  # Тому в .pas/.lpr/.inc він стає парою '', а в текстах — одним '.
  case $2 in
    *.pas|*.lpr|*.inc) apo="''" ;;
    *) apo="'" ;;
  esac
  sed -i \
    -e 's/—/-/g' -e 's/–/-/g' -e 's/―/-/g' \
    -e 's/«/"/g' -e 's/»/"/g' -e 's/“/"/g' -e 's/”/"/g' \
    -e "s/‘/$apo/g" -e "s/’/$apo/g" -e "s/ʼ/$apo/g" \
    -e 's/…/.../g' -e 's/×/x/g' -e 's/÷/\//g' \
    -e 's/→/->/g' -e 's/←/<-/g' -e 's/↔/<->/g' \
    -e 's/▶/>/g' -e 's/►/>/g' -e 's/◀/</g' -e 's/◄/</g' \
    -e 's/•/*/g' -e 's/·/*/g' -e 's/№/N/g' \
    -e 's/ / /g' -e 's/ / /g' -e 's/\t/ /g' \
    "$1"
}

# Чи це UTF-8: перевіряємо саме валідність UTF-8, а не представність у
# KOI8-U. Це різні речі: «—» чи «’» є валідним UTF-8, але відсутні в
# KOI8-U, і мовчазне «уже KOI8-U» тут було б неправдою.
is_utf8() {
  iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1
}

# Чи все з файлу представимо в KOI8-U.
is_representable() {
  iconv -f UTF-8 -t KOI8-U "$1" >/dev/null 2>&1
}

# Те саме, але після домовлених замін (--transliterate).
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
    echo "UNCLASSIFIED: $file — не UTF-8; кодування не визначене"
    return 2
  fi
  src_file=$file
  if [ "$translit" = 1 ]; then
    src_file=$work.src
    cp "$file" "$src_file"
    transliterate_file "$src_file" "$file" "$file"
    if ! iconv -f UTF-8 -t KOI8-U "$src_file" > "$work" 2>/dev/null; then
      rm -f "$work" "$src_file"
      echo "UNREPRESENTABLE: $file — лишились символи поза таблицею навіть після замін"
      return 3
    fi
    src_file=$work.src
  fi
  if ! iconv -f UTF-8 -t KOI8-U "$src_file" > "$work"; then
    rm -f "$work" "$src_file"
    echo "UNREPRESENTABLE: $file — є символи, яких немає в KOI8-U"
    return 3
  fi
  # Зворотний перехід мусить дати ті самі байти: інакше таблиця не кругова.
  if ! iconv -f KOI8-U -t UTF-8 "$work" | cmp -s - "$src_file"; then
    rm -f "$work"
    echo "FAIL: $file — зворотне перекодування не збігається"
    return 1
  fi
  if [ "$with_directive" = 1 ]; then
    sed -i 's/{\$codepage [Uu][Tt][Ff]8}/{$codepage koi8u}/g' "$work"
  else
    sed -i 's/{\$codepage [Uu][Tt][Ff]8}//g; s/{\$codepage koi8u}//g' "$work"
  fi
  # FPC �� ���� KOI8-U �� ������ ���Ҧ��� �������: �������� �������Φ
  # �������� ̦����̦� ������ ����� ��������� escapes. ������ ��
  # ������� Pascal-���������� (��� python/awk, ��� ������� guard).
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
        echo "�����: ����� $esc_tool - ̦������ �������� ������" >&2
      fi
      ;;
  esac
  case $mode in
    --write) mv "$work" "$file"; echo "OK: $file" ;;
    *) rm -f "$work"; echo "CHECK: $file — перекодується" ;;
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
        echo "UNCLASSIFIED: $file — не UTF-8; кодування не визначене"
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
