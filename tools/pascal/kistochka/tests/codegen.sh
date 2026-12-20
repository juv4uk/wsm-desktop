#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Зв╕рка генератора коду К╕сточки з FPC: та сама програма, той самий код виходу.
# Аргументи: <к╕сточка> <fpc> <тека приклад╕в> [прапорц╕ FPC...]
set -eu
kistochka=$1; fpc=$2; fixtures=$3; shift 3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Модул╕-ф╕кстури теж кажуть {$codepage KOI8U}. Стандартний FPC 3.2.2 не зна╓
# н╕ назви KOI8U, н╕ прапорця -Fm (карта кодово╖ стор╕нки ╓ лише у 3.3.1),
# тож для його прогону директиву в коп╕╖ прибира╓мо: байти в╕н чита╓ як ╓, ╕
# жодного перекодування не робить. Джерело в репозитор╕╖ лиша╓ться з назвою.
if [ -d "$fixtures/modules" ]; then
  mkdir -p "$work/modules"
  for m in "$fixtures"/modules/*.pas "$fixtures"/modules/*.pas.txt; do
    [ -f "$m" ] || continue
    LC_ALL=C sed -e 's/{$codepage KOI8-U}//' -e 's/{$codepage KOI8U}//' -e 's/{$codepage 21866}//' "$m" > "$work/modules/$(basename "$m")"
  done
fi
passed=0

# Час у м╕л╕секундах. Якщо date не вм╕╓ %N - поверта╓мо 0, ╕ час просто не показу╓ться.
now_ms() { date +%s%N 2>/dev/null | cut -c1-13 || echo 0; }

# П╕дсумки для анотац╕й: щоб бачити, куди руха╓мось, а не лише "зелено".
sum_fpc_ms=0; sum_k_ms=0; sum_fpc_bytes=0; sum_k_bytes=0; bench_n=0
# С╕чна "байт╕в на оператор": розм╕ри двох ф╕кстур з 50 ╕ 150 однаковими
# операторами. 0 означа╓ "не знайдено" ╕ вимика╓ зам╕р.
op_a_k=0; op_b_k=0

for source in "$fixtures"/*.pas "$fixtures"/*.pas.txt "$fixtures"/modules/*.pas "$fixtures"/modules/*.pas.txt; do
  [ -f "$source" ] || continue
  # Модул╕ лежать поруч ╕з програмами, що ╖х використовують: сам╕ вони не програми.
  case $source in
    */modules/*.pas)
      grep -qiE '^[[:space:]]*program[[:space:]]' "$source" || continue ;;
  esac
  name=$(basename "$source" .txt); name=${name%.pas}
  case $name in
    reject_*)
      if "$fpc" "$@" -Fu"$work/modules" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$source" >"$work/$name.fpc.log" 2>&1; then
        echo "FAIL: FPC accepted malformed conditional fixture $name"; exit 1
      fi
      if "$kistochka" "$source" >"$work/$name.parse.log" 2>&1; then
        echo "FAIL: К╕сточка прийняла некоректну умовну директиву $name"; exit 1
      fi
      echo "PASS: FPC ╕ К╕сточка в╕дхилили некоректну умовну директиву $name"
      ;;
    refuse_*)
      "$kistochka" "$source" >"$work/$name.parse.log" 2>&1 ||
        { cat "$work/$name.parse.log"; echo "FAIL: frontend в╕дхилив синтаксичний fixture $name"; exit 1; }
      if "$kistochka" -o "$work/$name.k" "$source" >"$work/$name.log" 2>&1; then
        echo "FAIL: backend згенерував ELF для неп╕дтриманого $name"; exit 1
      fi
      [ ! -e "$work/$name.k" ] || { echo "FAIL: п╕сля codegen-в╕дмови лишився файл $name"; exit 1; }
      echo "PASS: frontend прийняв $name; codegen в╕дмовив без ELF"
      ;;
    *)
      t0=$(now_ms)
      # Джерело каже сво╓ кодування прямо: {$codepage KOI8U}. Стандартний
      # FPC 3.2.2 ц╕╓╖ назви не зна╓ (╕ прапорця -Fm не ма╓), тож у коп╕╖ для
      # його прогону директиву прибира╓мо: байти в╕н чита╓ як ╓, без
      # перекодування. Джерело лиша╓ться правдивим для людей, К╕сточки й 3.3.1.
      fpc_src=$source
      # Написань два: KOI8-U (чинне для FPC) ╕ KOI8U (╕сторичне). Прибира╓мо
      # обидва - 3.2.2 не зна╓ жодного, а байти в╕н чита╓ як ╓.
      if LC_ALL=C grep -q -e '{$codepage KOI8-U}' -e '{$codepage KOI8U}' -e '{$codepage 21866}' "$source"; then
        fpc_src=$work/$name.fpc.pas
        LC_ALL=C sed -e 's/{$codepage KOI8-U}//' -e 's/{$codepage KOI8U}//' -e 's/{$codepage 21866}//' "$source" > "$fpc_src"
      fi
      "$fpc" "$@" -Fi"$fixtures" -Fu"$work/modules" -FU"$work" -FE"$work" -o"$work/$name.fpc" "$fpc_src" >"$work/$name.log" 2>&1 ||
        { cat "$work/$name.log"; exit 1; }
      fpc_ms=$(( $(now_ms) - t0 ))
      t0=$(now_ms)
      "$kistochka" -Fu"$fixtures/modules" -o "$work/$name.k" "$source" ||
        { echo "FAIL: К╕сточка не з╕брала $name"; exit 1; }
      k_ms=$(( $(now_ms) - t0 ))
      case $name in
        kernel_paramcount)
          expected=0; "$work/$name.fpc" alpha beta >"$work/$name.fpc.out" 2>/dev/null || expected=$?
          actual=0; "$work/$name.k" alpha beta >"$work/$name.k.out" 2>/dev/null || actual=$?
          ;;
        *)
          expected=0; "$work/$name.fpc" >"$work/$name.fpc.out" 2>/dev/null || expected=$?
          actual=0; "$work/$name.k" >"$work/$name.k.out" 2>/dev/null || actual=$?
          ;;
      esac
      [ "$expected" = "$actual" ] ||
        { echo "FAIL: $name - FPC повернув $expected, К╕сточка $actual"; exit 1; }
      # Той самий код виходу - ще не той самий результат: програма, що друку╓,
      # ма╓ друкувати байт у байт так само, як FPC.
      if ! cmp -s "$work/$name.fpc.out" "$work/$name.k.out"; then
        echo "FAIL: $name - вив╕д у stdout р╕зниться"
        echo "  FPC:      $(od -c "$work/$name.fpc.out" | head -5)"
        echo "  К╕сточка: $(od -c "$work/$name.k.out" | head -5)"
        exit 1
      fi
      fpc_bytes=$(wc -c <"$work/$name.fpc")
      k_bytes=$(wc -c <"$work/$name.k")
      case $name in
        kernel_operator_bytes_a) op_a_k=$k_bytes ;;
        kernel_operator_bytes_b) op_b_k=$k_bytes ;;
      esac
      sum_fpc_ms=$((sum_fpc_ms + fpc_ms)); sum_k_ms=$((sum_k_ms + k_ms))
      sum_fpc_bytes=$((sum_fpc_bytes + fpc_bytes)); sum_k_bytes=$((sum_k_bytes + k_bytes))
      bench_n=$((bench_n + 1))
      echo "PASS: $name = $actual, К╕сточка ${k_bytes} Б / FPC ${fpc_bytes} Б, ${k_ms} мс / ${fpc_ms} мс"
      ;;
  esac
  passed=$((passed + 1))
done
[ "$passed" -ge 1 ] || { echo "FAIL: нема╓ приклад╕в"; exit 1; }
echo "К╕сточка проти FPC: $passed перев╕рок"

# Анотац╕╖ в UI Actions: видно без в╕дкривання журналу, ╕ число лиша╓ться
# в кожному прогон╕ - це ╕ ╓ "куди руха╓мось".
if [ "$bench_n" -gt 0 ]; then
  echo "::notice title=К╕сточка vs FPC: розм╕р::К╕сточка $sum_k_bytes Б проти FPC $sum_fpc_bytes Б на $bench_n прикладах"
  echo "::notice title=К╕сточка vs FPC: час::К╕сточка $sum_k_ms мс проти FPC $sum_fpc_ms мс на $bench_n прикладах"
fi

# Ск╕льки кошту╓ один оператор R := R + 1. Метод с╕чно╖: стала частина
# (пролог, еп╕лог, заголовок ELF) однакова в обох ф╕кстурах, тож нахил м╕ж
# ╖хн╕ми розм╕рами - це варт╕сть самого оператора. Це число, яким м╕ряли
# 32 Б у #2387 ╕ яке печхол #2389 мав опустити нижче 24 Б.
if [ "$op_a_k" -gt 0 ] && [ "$op_b_k" -gt 0 ]; then
  per_op_k=$(( (op_b_k - op_a_k) / 100 ))
  echo "OPERATOR_BYTES=$per_op_k"
  # FPC сюди не беремо: його б╕нарник дом╕ну╓ стала частина рантайму, ╕
  # нахил виходить 0 Б - це не "FPC безкоштовний", а "метод не про нього".
  echo "::notice title=К╕сточка: байти на оператор::R := R + 1 - $per_op_k Б"
fi
