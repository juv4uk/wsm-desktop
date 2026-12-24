#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Відстань до самозбірки - міра простоти Кісточки, а не швидкості.
#
# Навіщо окремо від performance-журналу: там мілісекунди, а тут питання
# "наскільки близько Кісточка до того, щоб зібрати саму себе і що саме
# лишилося". Агент читає цей звіт і бачить наступний крок, а не відсотки.
#
# Що рахує:
#   parse   - скільком власним модулям Кісточка дає AST;
#   codegen - скільком дає образ ELF64;
#   відмови - файл, рядок/байт і код причини, по одній на модуль.
#
# Межа (ратчет) у selfbuild-baseline.txt: числа можуть лише зростати.
# Зменшення - FAIL: це регресія самозбору, навіть якщо все інше зелене.
#
# Дві частини:
#   1) справжня спроба самозбірки - Кісточка збирає власний драйвер
#      (вона сама тягне залежності рекурсивно, тож це найточніша міра);
#   2) звіт по модулях - що вже готове, а що ні.
#
# Використання: selfbuild_report.sh ШЛЯХ_ДО_kistochka-kernel-report ШЛЯХ_ДО_kistochka [КАТАЛОГ]
set -eu

report=${1:-}
kistochka=${2:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  kistochka=""
else
  case "$kistochka" in
    /*) ;;
    *) kistochka="$(CDPATH= cd -- "$(dirname -- "$kistochka")" && pwd)/$(basename -- "$kistochka")" ;;
  esac
fi
if [ -z "$report" ] || [ ! -x "$report" ]; then
  echo "SKIP: немає зібраного kistochka-kernel-report ($report)"
  exit 0
fi

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
dir=${3:-$here/..}
dir=$(CDPATH= cd -- "$dir" && pwd)
baseline=$here/selfbuild-baseline.txt
log=$(mktemp)
trap 'rm -f "$log"' EXIT

# Межі в інструменті стосуються корпусу ядра, тож для самозбору їх вимикаємо:
# тут міряємо рух відносно ратчета, а не абсолютний поріг.
KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
  "$report" "$dir" "$dir" >"$log" 2>&1 || {
    echo "FAIL: звіт завершився з помилкою"
    cat "$log"
    exit 1
  }

for module in kistochka.lpr kistochka_selftest.pas kistochka_resolver_selftest.pas; do
  if ! grep -Fq "codegen PASS    $module" "$log"; then
    echo "FAIL: звіт не зібрав $module з його транзитивними залежностями"
    cat "$log"
    exit 1
  fi
done
# kistochka_koi8u_literals.pas більше не тягне SysUtils/Classes: файли й
# каталоги читаються сисколами, тож модуль мусить збиратися.
if ! grep -Fq 'codegen PASS    kistochka_koi8u_literals.pas' "$log"; then
  echo "FAIL: звіт не зібрав kistochka_koi8u_literals.pas"
  cat "$log"
  exit 1
fi
# kistochka_kernel_report.pas більше не тягне ні SysUtils, ні cwstring: файли
# читає open(2)/read(0)/close(3), каталог - getdents64(217), середовище -
# /proc/self/environ, кириличні підписи - UTF-8 байтами літералів. Це
# останній модуль замикання uses, тож він теж мусить збиратися.
if ! grep -Fq 'codegen PASS    kistochka_kernel_report.pas' "$log"; then
  echo "FAIL: звіт не зібрав kistochka_kernel_report.pas"
  cat "$log"
  exit 1
fi
# Назва звіту є частиною його українського UTF-8 інтерфейсу. Сам збіг
# двійника з FPC цього не гарантує: обидві версії могли б однаково втратити текст.
if ! grep -Fq '== Покриття Кісточки:' "$log"; then
  echo "FAIL: звіт утратив український UTF-8 заголовок"
  cat "$log"
  exit 1
fi
# І жоден власний модуль замикання не має лишатися з NOT_YET/DEP_BLOCKED:
# саме це означає "Кісточка збирає саму себе".
if grep -Eq '^  (parse|codegen) (NOT_YET|DEP_BLOCKED) kistochka' "$log"; then
  echo "FAIL: власний модуль Кісточки не збирається"
  grep -E '^  (parse|codegen) (NOT_YET|DEP_BLOCKED) kistochka' "$log"
  exit 1
fi

line=$(grep '^KISTOCHKA_KERNEL_COVERAGE ' "$log" | tail -1)
if [ -z "$line" ]; then
  echo "FAIL: у звіті немає рядка KISTOCHKA_KERNEL_COVERAGE"
  cat "$log"
  exit 1
fi
parse=$(printf '%s\n' "$line" | sed -n 's/.*parse=\([0-9]*\)\/.*/\1/p')
codegen=$(printf '%s\n' "$line" | sed -n 's/.*codegen=\([0-9]*\)\/.*/\1/p')
if [ -z "$parse" ] || [ -z "$codegen" ]; then
  echo "FAIL: не вдалося розібрати числа з '$line'"
  exit 1
fi

# --- 1. Справжня спроба самозбірки -------------------------------------
driver_ok=0
if [ -n "$kistochka" ] && [ -x "$kistochka" ] && [ -f "$dir/kistochka.lpr" ]; then
  out=$(mktemp)
  if ( cd "$dir" && "$kistochka" --diag -o "$out.bin" -Fu . kistochka.lpr >"$out" 2>&1 ); then
    driver_ok=1
    echo "== Самозбірка драйвера =="
    echo "  ЗІБРАНО: Кісточка зібрала kistochka.lpr"
  else
    echo "== Самозбірка драйвера =="
    echo "  СТІНА: $(tail -1 "$out")"
  fi
  rm -f "$out" "$out.bin"
fi

# --- 2. Звіт по модулях -------------------------------------------------
# Перелік того, що лишилося: саме він і є "що робити далі".
# Спершу - модулі, без яких kistochka.lpr не збереться (замикання uses).
# Самотести й звіти теж показуємо, але окремо: вони не стіна самозбірки.
# .lpr не повторюємо в переліку залишкових блокерів: його реальна збірка
# окремо показана в частині 1, а успіх також перевіряє модульний звіт вище.
not_yet=$(grep -E '^  (parse|codegen) (NOT_YET|DEP_BLOCKED)' "$log" | sed 's/^  //' |
  grep -v 'kistochka\.lpr ' || true)
core=$(sed -n 's/^core=//p' "$baseline" 2>/dev/null)

echo "== Потрібні для самозбірки =="
blocking=0
for name in $core; do
  hit=$(printf '%s\n' "$not_yet" | grep -F " $name " || true)
  if [ -n "$hit" ]; then
    printf '%s\n' "$hit"
    blocking=$((blocking + 1))
  fi
done
[ "$blocking" -gt 0 ] || echo "  (усі проходять)"
if [ "$blocking" -gt 0 ]; then
  echo "FAIL: замикання uses має модуль, який Кісточка не збирає"
  exit 1
fi

echo "== Решта (самотести, звіти - не стіна самозбірки) =="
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
  echo "FAIL: самозбірка драйвера просла: $driver_ok < $base_driver"
  status=1
fi
if [ "$parse" -lt "$base_parse" ]; then
  echo "FAIL: розбір власних модулів просів: $parse < $base_parse"
  status=1
fi
if [ "$codegen" -lt "$base_codegen" ]; then
  echo "FAIL: кодогенерація власних модулів просіла: $codegen < $base_codegen"
  status=1
fi
if [ "$parse" -gt "$base_parse" ] || [ "$codegen" -gt "$base_codegen" ]; then
  echo "ПРОГРЕС: межу можна підняти в selfbuild-baseline.txt до parse=$parse codegen=$codegen"
fi
[ "$status" -eq 0 ] || exit 1

echo "SELFBUILD-REPORT-PASS: driver=$driver_ok parse=$parse codegen=$codegen"
