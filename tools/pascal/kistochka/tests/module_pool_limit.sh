#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межа пулу арен Кісточки: пул - типізований масив рівно з 16 арен
# (ArenaPoolModules). Кожен розібраний модуль бере одну арену, тож
# ланцюг із N модулів плюс головна програма займає N + 1 арен.
#
# Що перевіряємо:
#   1 арена (лише програма) - збирається;
#   4 арени зі спільною залежністю - збирається;
#   16 арен (15 модулів + програма) - збирається (це і є обіцяна межа);
#   17 арен - контрольована відмова кодом 2, без ELF;
#   33 арени - та сама відмова, а не переповнення Visiting[];
#   цикл uses - відмова кодом 1 «цикл між модулями».
#
# Кожен позитивний сценарій звіряється з FPC (другий аргумент, якщо є):
# той самий код виходу програми. Для негативної межі 17 арен FPC ланцюг
# збирає - це власна межа ресурсу Кісточки, тож перевіряємо, що Кісточка
# відмовляє чисто, а FPC приймає той самий ланцюг.
#
# Використання: module_pool_limit.sh КІСТОЧКА [FPC]
set -eu

kistochka=${1:-}
fpc=${2:-}

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi
if [ -n "$fpc" ] && ! command -v "$fpc" >/dev/null 2>&1; then
  echo "SKIP: немає FPC ($fpc)"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

checks=0

# build_chain DIR UNITS - ланцюг kpool1 -> kpool2 -> ... -> kpoolN і програма
# kp_main. Функція KPoolVal{i} кличе KPoolVal{i+1} і додає 1, остання
# повертає 1, тож програма перевіряє KPoolVal1() = UNITS: кожен модуль
# справді зібраний і викликаний, а не лише згаданий у uses. Ім'я функції не
# збігається з іменем модуля (kpool{i}): у FPC mode збіг читався б як
# кваліфіковане ім'я модуля.
build_chain() {
  dir=$1
  n=$2
  mkdir -p "$dir"
  i=1
  while [ "$i" -le "$n" ]; do
    next=$((i + 1))
    if [ "$i" -eq "$n" ]; then
      printf 'unit kpool%d;\ninterface\nfunction KPoolVal%d: LongInt;\nimplementation\nfunction KPoolVal%d: LongInt; begin KPoolVal%d := 1; end;\nend.\n' \
        "$i" "$i" "$i" "$i" >"$dir/kpool$i.pas"
    else
      printf 'unit kpool%d;\ninterface\nuses kpool%d;\nfunction KPoolVal%d: LongInt;\nimplementation\nfunction KPoolVal%d: LongInt; begin KPoolVal%d := KPoolVal%d() + 1; end;\nend.\n' \
        "$i" "$next" "$i" "$i" "$i" "$next" >"$dir/kpool$i.pas"
    fi
    i=$next
  done
  printf 'program kp_main;\nuses kpool1;\nbegin\nif KPoolVal1() <> %d then Halt(1);\nend.\n' \
    "$n" >"$dir/kp_main.pas"
}

# expect_ok NAME DIR - Кісточка мусить зібрати ELF, програма - вийти з 0;
# FPC (якщо передано) - зібрати той самий ланцюг і теж вийти з 0.
expect_ok() {
  name=$1
  dir=$2
  out=$dir/kp_main.elf
  rm -f "$out"
  if ! "$kistochka" -o "$out" "$dir/kp_main.pas" >"$dir/k.out" 2>&1; then
    echo "FAIL: $name - Кісточка не зібрала"
    sed -n '1,5p' "$dir/k.out"
    exit 1
  fi
  if [ ! -s "$out" ]; then
    echo "FAIL: $name - Кісточка не створила ELF"
    exit 1
  fi
  if ! "$out"; then
    echo "FAIL: $name - зібрана Кісточкою програма вийшла з ненульовим кодом"
    exit 1
  fi
  if [ -n "$fpc" ]; then
    rm -f "$dir/kp_main.fpc"
    if ! "$fpc" -Mfpc -Sh -O2 -vewn -FE"$dir" -FU"$dir" -o"$dir/kp_main.fpc" \
        "$dir/kp_main.pas" >"$dir/fpc.log" 2>&1; then
      echo "FAIL: $name - FPC не зібрав той самий ланцюг"
      sed -n '1,5p' "$dir/fpc.log"
      exit 1
    fi
    if ! "$dir/kp_main.fpc"; then
      echo "FAIL: $name - програма FPC вийшла з ненульовим кодом"
      exit 1
    fi
  fi
  checks=$((checks + 1))
  echo "PASS: $name - Кісточка і FPC зібрали й виконали з кодом 0"
}

# expect_refuse NAME DIR CODE TEXT - Кісточка мусить відмовити вказаним
# кодом із вказаним текстом і не лишити ELF.
expect_refuse() {
  name=$1
  dir=$2
  want_rc=$3
  want_text=$4
  out=$dir/kp_main.elf
  rm -f "$out"
  set +e
  "$kistochka" -o "$out" "$dir/kp_main.pas" >"$dir/k.out" 2>&1
  rc=$?
  set -e
  if [ "$rc" -ne "$want_rc" ]; then
    echo "FAIL: $name - очікували код $want_rc, отримали $rc"
    sed -n '1,5p' "$dir/k.out"
    exit 1
  fi
  if ! grep -qF "$want_text" "$dir/k.out"; then
    echo "FAIL: $name - відмова без тексту «$want_text»"
    sed -n '1,5p' "$dir/k.out"
    exit 1
  fi
  if [ -e "$out" ]; then
    echo "FAIL: $name - після відмови лишився ELF"
    exit 1
  fi
  checks=$((checks + 1))
  echo "PASS: $name - відмова кодом $want_rc: $want_text"
}

# 1 арена: сама програма без модулів.
mkdir -p "$work/one"
printf 'program kp_main;\nbegin\nend.\n' >"$work/one/kp_main.pas"
expect_ok "пул 1 арена (лише програма)" "$work/one"

# 4 арени: програма, два модулі й спільна залежність (її розбирають раз).
mkdir -p "$work/shared"
printf 'unit kshared;\ninterface\nfunction SharedValue: LongInt;\nimplementation\nfunction SharedValue: LongInt; begin SharedValue := 42; end;\nend.\n' \
  >"$work/shared/kshared.pas"
printf 'unit kpu1;\ninterface\nuses kshared;\nfunction PoolOne: LongInt;\nimplementation\nfunction PoolOne: LongInt; begin PoolOne := SharedValue + 1; end;\nend.\n' \
  >"$work/shared/kpu1.pas"
printf 'unit kpu2;\ninterface\nuses kshared;\nfunction PoolTwo: LongInt;\nimplementation\nfunction PoolTwo: LongInt; begin PoolTwo := SharedValue + 2; end;\nend.\n' \
  >"$work/shared/kpu2.pas"
printf 'program kp_main;\nuses kpu1, kpu2;\nbegin\nif PoolOne + PoolTwo <> 87 then Halt(1);\nend.\n' \
  >"$work/shared/kp_main.pas"
expect_ok "пул 4 арени зі спільною залежністю" "$work/shared"

# 16 арен: 15 модулів + програма - обіцяна межа пулу.
build_chain "$work/full16" 15
expect_ok "пул 16 арен (15 модулів + програма)" "$work/full16"

# 17 арен: 16 модулів + програма - відмова кодом 2.
build_chain "$work/over17" 16
expect_refuse "пул 17 арен (16 модулів + програма)" "$work/over17" 2 \
  "забагато модулів для пулу арен"
if [ -n "$fpc" ]; then
  if ! "$fpc" -Mfpc -Sh -O2 -vewn -FE"$work/over17" -FU"$work/over17" \
      -o"$work/over17/kp_main.fpc" "$work/over17/kp_main.pas" \
      >"$work/over17/fpc.log" 2>&1; then
    echo "FAIL: 17 арен - FPC теж відмовив, а межа має бути лише в Кісточки"
    sed -n '1,5p' "$work/over17/fpc.log"
    exit 1
  fi
  if ! "$work/over17/kp_main.fpc"; then
    echo "FAIL: 17 арен - програма FPC вийшла з ненульовим кодом"
    exit 1
  fi
  checks=$((checks + 1))
  echo "PASS: 17 арен - FPC збирає той самий ланцюг (межа лише в Кісточки)"
fi

# 33 арени: 32 модулі + програма - та сама відмова пулу, а не вихід за
# Visiting[] (той має 32 комірки).
build_chain "$work/over33" 32
expect_refuse "пул 33 арени (32 модулі + програма)" "$work/over33" 2 \
  "забагато модулів для пулу арен"

# Цикл uses: ka -> kb -> ka.
mkdir -p "$work/cycle"
printf 'unit ka;\ninterface\nuses kb;\nimplementation\nend.\n' >"$work/cycle/ka.pas"
printf 'unit kb;\ninterface\nuses ka;\nimplementation\nend.\n' >"$work/cycle/kb.pas"
printf 'program kp_main;\nuses ka;\nbegin\nend.\n' >"$work/cycle/kp_main.pas"
expect_refuse "цикл uses" "$work/cycle" 1 "цикл між модулями"
if [ -n "$fpc" ]; then
  set +e
  "$fpc" -Mfpc -Sh -O2 -vewn -FE"$work/cycle" -FU"$work/cycle" \
    -o"$work/cycle/kp_main.fpc" "$work/cycle/kp_main.pas" \
    >"$work/cycle/fpc.log" 2>&1
  fpc_rc=$?
  set -e
  if [ "$fpc_rc" -eq 0 ]; then
    echo "FAIL: цикл uses - FPC прийняв цикл"
    exit 1
  fi
  checks=$((checks + 1))
  echo "PASS: цикл uses - FPC теж відхилив (код $fpc_rc)"
fi

echo "PASS: межа пулу арен перевірена ($checks сценаріїв)"
