#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Бенчмарк Кісточки на справжньому корпусі: скільки часу йде на розбір і
# скільки на повний прогін із кодогенерацією. Диференційні фікстури для
# цього не годяться: там 1-5 мс на файл, і майже весь час — запуск
# процесу, а не робота компілятора.
#
# Два прогони на кожен файл:
#   розбір   — kistochka ФАЙЛ (без -o): драйвер лише розбирає і виходить 0;
#   повний   — kistochka -o ВИХІД ФАЙЛ: розбір плюс кодогенерація.
# Різницю між ними НЕ друкуємо: поки що 21 з 25 файлів відмовляє в
# кодогенерації, і різниця мірила б шлях до відмови, а не вартість
# кодогенерації. Коли покриття виросте, різниця стане осмисленою.
#
# Нічого не валить: це вимір, а не перевірка. Друк у ::notice, щоб число
# було видно в CI, і рядок CORPUS_BENCH для машинного читання.
#
# Використання: corpus_bench.sh КІСТОЧКА КАТАЛОГ [ПОВТОРІВ]

set -eu

kistochka=${1:-}
corpus=${2:-}
runs=${3:-3}

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi
if [ -z "$corpus" ] || [ ! -d "$corpus" ]; then
  echo "SKIP: немає каталогу корпусу ($corpus)"
  exit 0
fi

now_ms() {
  if date +%s%3N >/dev/null 2>&1; then
    date +%s%3N
  else
    echo $(( $(date +%s) * 1000 ))
  fi
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

parse_ms=0
full_ms=0
files=0
parse_ok=0
codegen_ok=0

# best_of ПОВТОРІВ -- команда...; друкує найкращий час у мс,
# код виходу 0, якщо хоч один прогін був успішний.
best_of() {
  n=$1
  shift
  best=""
  good=1
  i=0
  while [ "$i" -lt "$n" ]; do
    start=$(now_ms)
    if "$@" >"$work/out" 2>&1; then
      good=0
    fi
    end=$(now_ms)
    ms=$((end - start))
    if [ -z "$best" ] || [ "$ms" -lt "$best" ]; then
      best=$ms
    fi
    i=$((i + 1))
  done
  echo "$best"
  return "$good"
}

for source in "$corpus"/*.pas; do
  [ -f "$source" ] || continue
  files=$((files + 1))

  t=$(best_of "$runs" "$kistochka" "$source") && parse_ok=$((parse_ok + 1))
  parse_ms=$((parse_ms + t))

  t=$(best_of "$runs" "$kistochka" -o "$work/image" "$source") && codegen_ok=$((codegen_ok + 1))
  full_ms=$((full_ms + t))
  echo "$t $(basename "$source")" >>"$work/times"
done

if [ "$files" -eq 0 ]; then
  echo "SKIP: у $corpus немає *.pas"
  exit 0
fi

echo "== Кісточка: корпус $corpus =="
echo "найповільніші файли за повним прогоном (найкращий із $runs):"
sort -rn "$work/times" | head -5 | while read -r ms name; do
  echo "  $name ${ms} мс"
done
echo "розбір (без кодогенерації): ${parse_ms} мс, прийнято $parse_ok/$files"
echo "повний прогін: ${full_ms} мс, кодогенерація вдалася для $codegen_ok/$files"
echo "CORPUS_BENCH files=$files parse_ms=$parse_ms parse_ok=$parse_ok full_ms=$full_ms codegen_ok=$codegen_ok runs=$runs"
echo "::notice title=Кісточка: час на корпусі::розбір ${parse_ms} мс ($parse_ok/$files), повний прогін ${full_ms} мс ($codegen_ok/$files)"
