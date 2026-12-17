#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звірка генератора коду Кісточки з FPC: та сама програма, той самий код виходу.
# Аргументи: <кісточка> <fpc> <тека прикладів> [прапорці FPC...]
set -eu
kistochka=$1; fpc=$2; fixtures=$3; shift 3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
passed=0

for source in "$fixtures"/*.pas "$fixtures"/*.pas.txt "$fixtures"/modules/*.pas "$fixtures"/modules/*.pas.txt; do
  # Модулі лежать поруч із програмами, що їх використовують: самі вони не програми.
  case $source in
    */modules/*.pas)
      grep -qiE '^[[:space:]]*program[[:space:]]' "$source" || continue ;;
  esac
  name=$(basename "$source" .txt); name=${name%.pas}
  case $name in
    refuse_*)
      "$kistochka" "$source" >"$work/$name.parse.log" 2>&1 ||
        { cat "$work/$name.parse.log"; echo "FAIL: frontend відхилив синтаксичний fixture $name"; exit 1; }
      if "$kistochka" -o "$work/$name.k" "$source" >"$work/$name.log" 2>&1; then
        echo "FAIL: backend згенерував ELF для непідтриманого $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: після codegen-відмови лишився файл $name"; exit 1; }
      echo "PASS: frontend прийняв $name; codegen відмовив без ELF"
      ;;
    *)
      "$fpc" "$@" -Fu"$fixtures/modules" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.log" 2>&1 ||
        { cat "$work/$name.log"; exit 1; }
      "$kistochka" -Fu"$fixtures/modules" -o "$work/$name.k" "$source" ||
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
