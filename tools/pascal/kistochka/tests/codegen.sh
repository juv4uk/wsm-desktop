#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Звірка генератора коду Кісточки з FPC: та сама програма, той самий код виходу.
# Аргументи: <кісточка> <fpc> <тека прикладів> [прапорці FPC...]
set -eu
kistochka=$1; fpc=$2; fixtures=$3; shift 3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
passed=0

# Час у мілісекундах. Якщо date не вміє %N — повертаємо 0, і час просто не показується.
now_ms() { date +%s%N 2>/dev/null | cut -c1-13 || echo 0; }

# Підсумки для анотацій: щоб бачити, куди рухаємось, а не лише «зелено».
sum_fpc_ms=0; sum_k_ms=0; sum_fpc_bytes=0; sum_k_bytes=0; bench_n=0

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
      t0=$(now_ms)
      "$fpc" "$@" -Fu"$fixtures/modules" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.log" 2>&1 ||
        { cat "$work/$name.log"; exit 1; }
      fpc_ms=$(( $(now_ms) - t0 ))
      t0=$(now_ms)
      "$kistochka" -Fu"$fixtures/modules" -o "$work/$name.k" "$source" ||
        { echo "FAIL: Кісточка не зібрала $name"; exit 1; }
      k_ms=$(( $(now_ms) - t0 ))
      expected=0; "$work/$name.fpc" >/dev/null 2>&1 || expected=$?
      actual=0; "$work/$name.k" >/dev/null 2>&1 || actual=$?
      [ "$expected" = "$actual" ] ||
        { echo "FAIL: $name — FPC повернув $expected, Кісточка $actual"; exit 1; }
      fpc_bytes=$(wc -c <"$work/$name.fpc")
      k_bytes=$(wc -c <"$work/$name.k")
      sum_fpc_ms=$((sum_fpc_ms + fpc_ms)); sum_k_ms=$((sum_k_ms + k_ms))
      sum_fpc_bytes=$((sum_fpc_bytes + fpc_bytes)); sum_k_bytes=$((sum_k_bytes + k_bytes))
      bench_n=$((bench_n + 1))
      echo "PASS: $name = $actual, Кісточка ${k_bytes} Б / FPC ${fpc_bytes} Б, ${k_ms} мс / ${fpc_ms} мс"
      ;;
  esac
  passed=$((passed + 1))
done
[ "$passed" -ge 1 ] || { echo "FAIL: немає прикладів"; exit 1; }
echo "Кісточка проти FPC: $passed перевірок"

# Анотації в UI Actions: видно без відкривання журналу, і число лишається
# в кожному прогоні — це і є «куди рухаємось».
if [ "$bench_n" -gt 0 ]; then
  echo "::notice title=Кісточка vs FPC: розмір::Кісточка $sum_k_bytes Б проти FPC $sum_fpc_bytes Б на $bench_n прикладах"
  echo "::notice title=Кісточка vs FPC: час::Кісточка $sum_k_ms мс проти FPC $sum_fpc_ms мс на $bench_n прикладах"
fi
