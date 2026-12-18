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
# --substitute дозволяє замінити символи, яких у KOI8-U немає, на ASCII-
# відповідники за явною таблицею нижче. Без цього прапорця такі файли
# лишаються недоторканими (жодної тихої втрати символу). Кожна заміна
# рахується й друкується підсумком, щоб рішення було видно в diff.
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
substitute=0
while : ; do
  case ${1:-} in
    --with-directive) with_directive=1; shift ;;
    --substitute) substitute=1; shift ;;
    *) break ;;
  esac
done

[ "$#" -gt 0 ] || { echo "ПОМИЛКА: немає файлів" >&2; exit 2; }

command -v iconv >/dev/null 2>&1 || { echo "ПОМИЛКА: немає iconv" >&2; exit 2; }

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

has_non_ascii() {
  LC_ALL=C grep -q '[^ -~	]' "$1" 2>/dev/null
}

# Символи, яких немає в KOI8-U, і їхні ASCII-відповідники. Порядок
# важливий: довші послідовності замінюються першими.
#   — і – (тире)          -> -
#   « » “ ” (лапки)       -> "
#   ’ ‘ ʼ (апострофи)     -> '
#   … (многоточіє)        -> ...
#   → ↔ ← (стрілки)       -> ->, <->, <-
#   ▶ ► ◀ ◄ (трикутники)  -> >, >, <, <
#   × (множення)          -> x
#   − (мінус)             -> -
#   ✓ ✗                   -> +, x
#   • (буліт)             -> *
# У джерелах Pascal апостроф УСЕРЕДИНІ рядкового літерала закриває рядок,
# тож типографський апостроф там замінюється на подвоєний ('') - це єдиний
# законний спосіб. У решті файлів (.md, .sh, .txt) досить одинарного.
subst_map() {
  case $1 in
    *.pas|*.lpr|*.inc) apo="''" ;;
    *) apo="'" ;;
  esac
  sed -e 's/—/-/g' -e 's/–/-/g' \
      -e 's/«/"/g' -e 's/»/"/g' -e 's/“/"/g' -e 's/”/"/g' \
      -e "s/’/$apo/g" -e "s/‘/$apo/g" -e "s/ʼ/$apo/g" \
      -e 's/…/.../g' \
      -e 's/↔/<->/g' -e 's/→/->/g' -e 's/←/<-/g' \
      -e 's/▶/>/g' -e 's/►/>/g' -e 's/◀/</g' -e 's/◄/</g' \
      -e 's/×/x/g' -e 's/−/-/g' -e 's/✓/+/g' -e 's/✗/x/g' -e 's/•/*/g'
}

convert_one() {
  file=$1
  work=$(mktemp)
  if ! is_utf8 "$file"; then
    rm -f "$work"
    echo "SKIP: $file — не UTF-8 (уже KOI8-U або інше кодування)"
    return 2
  fi
  if [ "$substitute" = 1 ]; then
    src=$(mktemp)
    subst_map "$file" < "$file" > "$src"
  else
    src=$file
  fi
  if ! iconv -f UTF-8 -t KOI8-U "$src" > "$work"; then
    rm -f "$work"; [ "$src" = "$file" ] || rm -f "$src"
    echo "UNREPRESENTABLE: $file — є символи, яких немає в KOI8-U"
    return 3
  fi
  if [ "$substitute" = 1 ]; then
    n=$(cmp -s "$src" "$file" && echo 0 || diff "$file" "$src" | grep -c '^<' || true)
    [ "${n:-0}" -gt 0 ] && echo "SUBSTITUTED: $file — рядків зі замінами: $n"
  fi
  [ "$src" = "$file" ] || rm -f "$src"
  # Зворотний перехід мусить дати ті самі байти: інакше таблиця не кругова.
  if [ "$substitute" = 1 ]; then
    ref=$(mktemp); subst_map "$file" < "$file" > "$ref"
  else
    ref=$file
  fi
  if ! iconv -f KOI8-U -t UTF-8 "$work" | cmp -s - "$ref"; then
    [ "$substitute" = 1 ] && rm -f "$ref"
    rm -f "$work"
    echo "FAIL: $file — зворотне перекодування не збігається"
    return 1
  fi
  [ "$substitute" = 1 ] && rm -f "$ref"
  # Директиву кодування прибираємо ЛИШЕ поза рядковими літералами: у
  # kistochka_lexer.pas ті самі слова стоять елементами білого списку, і
  # глобальний sed з'їдав їх, роблячи порожній елемент, який потім
  # «приймав» будь-яку директиву. Самотест лексера це й спіймав.
  if [ "$with_directive" = 1 ]; then
    sed -i 's/{\$codepage [Uu][Tt][Ff]8}/{$codepage koi8u}/g' "$work"
  else
    # q скидається на КОЖНОМУ рядку: рядковий літерал у Pascal не
    # переноситься, а апостроф у коментарі (ім'я, об'єкт) інакше зіпсував
    # би стан до кінця файлу - саме через це білий список директив і
    # спорожнів у першій спробі.
    awk '
      {
        q=0; out=""; n=length($0); i=1;
        while (i<=n) {
          c=substr($0,i,1);
          if (c=="\047") { q=1-q; out=out c; i++; continue }
          if (q==0 && substr($0,i,10)=="{$codepage") {
            rest=substr($0,i); j=index(rest,"}");
            if (j>0) { i=i+j; continue }
          }
          out=out c; i++
        }
        print out
      }' "$work" > "$work.tmp" && mv "$work.tmp" "$work"
  fi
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
    # .sh теж перекодовуємо: скрипти звіряють вивід компілятора через grep,
    # і якщо джерело вже KOI8-U, а скрипт ще UTF-8, звірка ламається -
    # саме так упав module_pool_limit.sh.
    list=$(find "$target" -type f \( -name '*.pas' -o -name '*.lpr' -o -name '*.inc' -o -name '*.sh' -o -name '*.md' \) | sort)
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

echo "KOI8U-CONVERT mode=$mode files=$total convertible=$changed unrepresentable=$unrep already_koi8u=$skipped failed=$failed directive=$with_directive"
[ "$failed" -eq 0 ]
