#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звірка генератора коду Кісточки з FPC: та сама програма, той самий код виходу.
# Аргументи: <кісточка> <fpc> <тека прикладів> [прапорці FPC...]
set -eu
kistochka=$1; fpc=$2; fixtures=$3; shift 3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
passed=0

for source in "$fixtures"/*.pas "$fixtures"/*.pas.txt; do
  name=$(basename "$source" .txt); name=${name%.pas}
  case $name in
    refuse_*)
      if "$kistochka" -o "$work/$name.k" "$source" >"$work/$name.log" 2>&1; then
        echo "FAIL: Кісточка прийняла $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: після відмови лишився файл $name"; exit 1; }
      ;;
    *)
      "$fpc" "$@" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.log" 2>&1 ||
        { cat "$work/$name.log"; exit 1; }
      "$kistochka" -o "$work/$name.k" "$source" ||
        { echo "FAIL: Кісточка не зібрала $name"; exit 1; }
      expected=0; "$work/$name.fpc" >/dev/null 2>&1 || expected=$?
      actual=0; "$work/$name.k" >/dev/null 2>&1 || actual=$?
      [ "$expected" = "$actual" ] ||
        { echo "FAIL: $name — FPC повернув $expected, Кісточка $actual"; exit 1; }
      echo "PASS: $name = $actual, $(wc -c <"$work/$name.k") байт"
      ;;
  esac
  passed=$((passed + 1))
done
[ "$passed" -ge 1 ] || { echo "FAIL: немає прикладів"; exit 1; }
echo "Кісточка проти FPC: $passed перевірок"
