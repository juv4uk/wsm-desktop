#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Двійник звіту, зібраний самою Кісточкою, мусить працювати так само, як
# зібраний FPC: кодогенерація модуля ще не доказ, що програма поводиться
# правильно. Звіт будує рядки через SetLength/Move і читає джерело двома
# проходами саме тому, що конкатенація й Copy кладуть блок у тимчасову арену
# кадру (зберігати його не можна), конкатенація ріже дані на 231 байті, а купа
# SetLength не звільняється. Тут ця межа стережеться: вивід обох збірок
# мусить бути побайтово той самий.
#
# Використання: selfbuild_report_selfhost.sh ШЛЯХ_ДО_kernel-report ШЛЯХ_ДО_kistochka [КАТАЛОГ]
set -eu
LC_ALL=C.UTF-8; export LC_ALL

report=${1:-}
kistochka=${2:-}
if [ -z "$report" ] || [ ! -x "$report" ]; then
  echo "SKIP: немає зібраного kistochka-kernel-report ($report)"
  exit 0
fi
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi
case "$report" in
  /*) ;;
  *) report="$(CDPATH= cd -- "$(dirname -- "$report")" && pwd)/$(basename -- "$report")" ;;
esac
case "$kistochka" in
  /*) ;;
  *) kistochka="$(CDPATH= cd -- "$(dirname -- "$kistochka")" && pwd)/$(basename -- "$kistochka")" ;;
esac

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
dir=${3:-$here/..}
dir=$(CDPATH= cd -- "$dir" && pwd)
root=$(CDPATH= cd -- "$dir/../../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Збираємо звіт Кісточкою з тих самих джерел, що й FPC-збірка.
if ! "$kistochka" --diag -o "$tmp/report" -Fu "$dir" \
    "$dir/kistochka_kernel_report.pas" >"$tmp/build.log" 2>&1; then
  echo "FAIL: Кісточка не зібрала kistochka_kernel_report.pas"
  cat "$tmp/build.log"
  exit 1
fi
if [ ! -x "$tmp/report" ]; then
  echo "FAIL: Кісточка не створила образу звіту"
  cat "$tmp/build.log"
  exit 1
fi

# Порівнюємо вивід обох збірок на одному корпусі: межі покриття вимкнені,
# бо тут ідеться про поведінку, а не про числа.
compare_on() {
  corpus=$1
  shift
  KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
    "$report" "$corpus" "$@" >"$tmp/fpc.out" 2>&1 || true
  KISTOCHKA_COVERAGE_MIN_PARSE=- KISTOCHKA_COVERAGE_MIN_CODEGEN=- \
    "$tmp/report" "$corpus" "$@" >"$tmp/self.out" 2>&1 || true
  if ! cmp -s "$tmp/fpc.out" "$tmp/self.out"; then
    echo "FAIL: вивід звіту, зібраного Кісточкою, відрізняється на $corpus"
    diff -u "$tmp/fpc.out" "$tmp/self.out" | head -20
    exit 1
  fi
  if ! grep -Fq 'KISTOCHKA_KERNEL_COVERAGE target=linux parse=' "$tmp/self.out"; then
    echo "FAIL: двійник звіту, зібраний Кісточкою, не дійшов до підсумку"
    cat "$tmp/self.out"
    exit 1
  fi
}

compare_on "$dir" "$dir"
echo "PASS: двійник звіту, зібраний Кісточкою, дає той самий вивід на власних модулях"

if [ -d "$root/kernel/src" ]; then
  compare_on "$root/kernel/src" "$root/kernel" "$root/ui/src"
  echo "PASS: двійник звіту, зібраний Кісточкою, дає той самий вивід на корпусі ядра"
fi
