#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Двійник, який Кісточка збирає сама, мусить не лише існувати, а й давати
# той самий вивід, що й FPC-збірка.
#
# selfbuild_report.sh перевіряє, що Кісточка дає образу кожному власному
# модулю; selfbuild_stage_chain.sh - що зібраний нею драйвер збирає себе
# далі. Ні той, ні той не дивиться на те, що зібрана двійка робить.
# А вона вміє мовчати неправильно: конкатенація AnsiString у Кісточки
# вкладається в 231 байт, тож джерело модуля обрізалося до 231 байта, а
# локальний буфер getdents64 у ListDirectory з'їдав параметр Dir, і звіт
# друкував порожній каталог і 0 файлів. Обидва рази код виходу був 0.
#
# Тому тут звіряємо побайтно: FPC-збірка проти збірки Кісточкою, на теці
# самої Кісточки (17 модулів) і на парі дрібних фікстур.
#
# Вжиток: selfbuild_binary_match.sh <kistochka> <kistochka-kernel-report> <тека джерел>
set -eu
LC_ALL=C.UTF-8; export LC_ALL

kistochka=${1:-}
report=${2:-}
source_dir=${3:-}
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

for path in "$kistochka" "$report"; do
  case "$path" in
    '') echo "FAIL: не передано шлях до зібраної програми" >&2; exit 1 ;;
  esac
  [ -x "$path" ] || { echo "FAIL: немає зібраної програми: $path" >&2; exit 1; }
done
# Скрипт заходить у теку джерел, тож відносні шляхи мусять стати абсолютними.
case "$kistochka" in
  /*) ;;
  *) kistochka="$(CDPATH= cd -- "$(dirname -- "$kistochka")" && pwd)/$(basename -- "$kistochka")" ;;
esac
case "$report" in
  /*) ;;
  *) report="$(CDPATH= cd -- "$(dirname -- "$report")" && pwd)/$(basename -- "$report")" ;;
esac
[ -d "$source_dir" ] || { echo "FAIL: немає теки джерел: $source_dir" >&2; exit 1; }
source_dir=$(CDPATH= cd -- "$source_dir" && pwd)
fixtures=$here/repeat_report
[ -d "$fixtures" ] || { echo "FAIL: немає теки фікстур: $fixtures" >&2; exit 1; }

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

# Збірка звіту Кісточкою. --diag друкує діагностику в stderr, тому лог
# тримаємо окремо: інакше він змішався б із виводом самої програми.
if ! ( cd "$source_dir" && "$kistochka" --diag -o "$tmp_dir/report.self" \
    -Fu . kistochka_kernel_report.pas ) >"$tmp_dir/build.log" 2>&1; then
  cat "$tmp_dir/build.log"
  echo 'FAIL: Кісточка не зібрала kistochka_kernel_report.pas' >&2
  exit 1
fi
[ -s "$tmp_dir/report.self" ] || {
  echo 'FAIL: збірка Кісточкою не дала файлу' >&2
  exit 1
}
chmod +x "$tmp_dir/report.self"

# Нижні межі звіту вимикаємо: міряємо не поріг, а однаковість виводу.
status=0
for dir in "$source_dir" "$fixtures"; do
  name=$(basename "$dir")
  KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
    "$report" "$dir" >"$tmp_dir/$name.fpc.out" 2>&1 || status=$?
  KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
    "$tmp_dir/report.self" "$dir" >"$tmp_dir/$name.self.out" 2>&1 || status=$?
  if ! cmp -s "$tmp_dir/$name.fpc.out" "$tmp_dir/$name.self.out"; then
    echo "FAIL: двійник, зібраний Кісточкою, розійшовся з FPC-збіркою на теці $name"
    diff "$tmp_dir/$name.fpc.out" "$tmp_dir/$name.self.out" | head -20
    exit 1
  fi
  # Порожній каталог - саме та тиха відмова, яку ця перевірка ловить.
  if ! awk '
    {
      marker = 0
      target = 0
      parsed = -1
      total = -1
      for (i = 1; i <= NF; i++) {
        if ($i == "KISTOCHKA_KERNEL_COVERAGE") marker = 1
        if ($i == "target=linux") target = 1
        if ($i ~ /^parse=[0-9]+\/[0-9]+$/) {
          split($i, value, /[=\/]/)
          parsed = value[2] + 0
          total = value[3] + 0
        }
      }
      if (marker && target && parsed > 0 && total > 0) found = 1
    }
    END { exit !found }
  ' "$tmp_dir/$name.self.out"; then
    cat "$tmp_dir/$name.self.out"
    echo "FAIL: двійник на теці $name не розібрав жодного файлу" >&2
    exit 1
  fi
done
[ "$status" = 0 ] || {
  echo "FAIL: звіт вийшов із кодом $status" >&2
  exit 1
}

echo "PASS: двійник звіту, зібраний Кісточкою, дає побайтно той самий вивід, що й FPC-збірка"
