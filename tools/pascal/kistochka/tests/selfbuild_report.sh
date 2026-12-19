#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# В╕дстань до самозб╕рки - м╕ра простоти К╕сточки, а не швидкост╕.
#
# Нав╕що окремо в╕д performance-журналу: там м╕л╕секунди, а тут питання
# "наск╕льки близько К╕сточка до того, щоб з╕брати саму себе ╕ що саме
# лишилося". Агент чита╓ цей зв╕т ╕ бачить наступний крок, а не в╕дсотки.
#
# Що раху╓:
#   parse   - ск╕льком власним модулям К╕сточка да╓ AST;
#   codegen - ск╕льком да╓ образ ELF64;
#   в╕дмови - файл, рядок/байт ╕ код причини, по одн╕й на модуль.
#
# Межа (ратчет) у selfbuild-baseline.txt: числа можуть лише зростати.
# Зменшення - FAIL: це регрес╕я самозбору, нав╕ть якщо все ╕нше зелене.
#
# Дв╕ частини:
#   1) справжня спроба самозб╕рки - К╕сточка збира╓ власний драйвер
#      (вона сама тягне залежност╕ рекурсивно, тож це найточн╕ша м╕ра);
#   2) зв╕т по модулях - що вже готове, а що н╕.
#
# Використання: selfbuild_report.sh ШЛЯХ_ДО_kistochka-kernel-report ШЛЯХ_ДО_kistochka [КАТАЛОГ]
set -eu

report=${1:-}
kistochka=${2:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  kistochka=""
else
  case "$kistochka" in
    /*) ;;
    *) kistochka="$(CDPATH= cd -- "$(dirname -- "$kistochka")" && pwd)/$(basename -- "$kistochka")" ;;
  esac
fi
if [ -z "$report" ] || [ ! -x "$report" ]; then
  echo "SKIP: нема╓ з╕браного kistochka-kernel-report ($report)"
  exit 0
fi

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
dir=${3:-$here/..}
dir=$(CDPATH= cd -- "$dir" && pwd)
baseline=$here/selfbuild-baseline.txt
log=$(mktemp)
trap 'rm -f "$log"' EXIT

# Меж╕ в ╕нструмент╕ стосуються корпусу ядра, тож для самозбору ╖х вимика╓мо:
# тут м╕ря╓мо рух в╕дносно ратчета, а не абсолютний пор╕г.
KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
  "$report" "$dir" "$dir" >"$log" 2>&1 || {
    echo "FAIL: зв╕т завершився з помилкою"
    cat "$log"
    exit 1
  }

line=$(grep '^KISTOCHKA_KERNEL_COVERAGE ' "$log" | tail -1)
if [ -z "$line" ]; then
  echo "FAIL: у зв╕т╕ нема╓ рядка KISTOCHKA_KERNEL_COVERAGE"
  cat "$log"
  exit 1
fi
parse=$(printf '%s\n' "$line" | sed -n 's/.*parse=\([0-9]*\)\/.*/\1/p')
codegen=$(printf '%s\n' "$line" | sed -n 's/.*codegen=\([0-9]*\)\/.*/\1/p')
if [ -z "$parse" ] || [ -z "$codegen" ]; then
  echo "FAIL: не вдалося роз╕брати числа з '$line'"
  exit 1
fi

# --- 1. Справжня спроба самозб╕рки -------------------------------------
driver_ok=0
if [ -n "$kistochka" ] && [ -x "$kistochka" ] && [ -f "$dir/kistochka.lpr" ]; then
  out=$(mktemp)
  if ( cd "$dir" && "$kistochka" --diag -o "$out.bin" -Fu . kistochka.lpr >"$out" 2>&1 ); then
    driver_ok=1
    echo "== Самозб╕рка драйвера =="
    echo "  З╤БРАНО: К╕сточка з╕брала kistochka.lpr"
  else
    echo "== Самозб╕рка драйвера =="
    echo "  СТ╤НА: $(tail -1 "$out")"
  fi
  rm -f "$out" "$out.bin"
fi

# --- 2. Зв╕т по модулях -------------------------------------------------
# Перел╕к того, що лишилося: саме в╕н ╕ ╓ "що робити дал╕".
# Спершу - модул╕, без яких kistochka.lpr не збереться (замикання uses).
# Самотести й зв╕ти теж показу╓мо, але окремо: вони не ст╕на самозб╕рки.
# .lpr показу╓мо лише в частин╕ 1 (справжня спроба): у зв╕т╕ по модулях
# в╕н вигляда╓ як в╕дмова через синтетичну обгортку, ╕ це заплуту╓.
not_yet=$(grep -E '^  (parse|codegen) NOT_YET' "$log" | sed 's/^  //' |
  grep -v 'kistochka\.lpr ' || true)
core=$(sed -n 's/^core=//p' "$baseline" 2>/dev/null)

echo "== Потр╕бн╕ для самозб╕рки =="
blocking=0
for name in $core; do
  hit=$(printf '%s\n' "$not_yet" | grep -F " $name " || true)
  if [ -n "$hit" ]; then
    printf '%s\n' "$hit"
    blocking=$((blocking + 1))
  fi
done
[ "$blocking" -gt 0 ] || echo "  (ус╕ проходять)"

echo "== Решта (самотести, зв╕ти - не ст╕на самозб╕рки) =="
printf '%s\n' "$not_yet" | while IFS= read -r row; do
  [ -n "$row" ] || continue
  skip=0
  for name in $core; do
    case $row in *" $name "*) skip=1 ;; esac
  done
  [ "$skip" -eq 1 ] || printf '%s\n' "$row"
done

base_parse=$(sed -n 's/^parse=//p' "$baseline" 2>/dev/null | head -1)
base_codegen=$(sed -n 's/^codegen=//p' "$baseline" 2>/dev/null | head -1)
[ -n "$base_parse" ] || base_parse=0
[ -n "$base_codegen" ] || base_codegen=0

base_driver=$(sed -n 's/^driver=//p' "$baseline" 2>/dev/null | head -1)
[ -n "$base_driver" ] || base_driver=0

echo "driver=$driver_ok (база $base_driver) parse=$parse (база $base_parse) codegen=$codegen (база $base_codegen)"

status=0
if [ "$driver_ok" -lt "$base_driver" ]; then
  echo "FAIL: самозб╕рка драйвера просла: $driver_ok < $base_driver"
  status=1
fi
if [ "$parse" -lt "$base_parse" ]; then
  echo "FAIL: розб╕р власних модул╕в прос╕в: $parse < $base_parse"
  status=1
fi
if [ "$codegen" -lt "$base_codegen" ]; then
  echo "FAIL: кодогенерац╕я власних модул╕в прос╕ла: $codegen < $base_codegen"
  status=1
fi
if [ "$parse" -gt "$base_parse" ] || [ "$codegen" -gt "$base_codegen" ]; then
  echo "ПРОГРЕС: межу можна п╕дняти в selfbuild-baseline.txt до parse=$parse codegen=$codegen"
fi
[ "$status" -eq 0 ] || exit 1

echo "SELFBUILD-REPORT-PASS: driver=$driver_ok parse=$parse codegen=$codegen"
