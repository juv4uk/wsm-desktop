#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Бенчмарк Кісточки на справжньому корпусі: скільки часу йде на розбір і
# кодогенерацію файлів ядра. Диференційні фікстури для цього не годяться:
# там 1-5 мс, і майже весь час — запуск процесу, а не робота компілятора.
#
# Нічого не валить: це вимір, а не перевірка. Друк у ::notice, щоб число
# було видно в CI, і рядок CORPUS_BENCH для машинного читання.
#
# Міряються дві речі на кожен файл: повний прогін (розбір + кодогенерація)
# і розбір окремо (--ast). Різниця показує, скільки додає саме
# кодогенерація — без цього розділення не видно, що оптимізувати.
#
# Застереження: якщо файл відмовляє в кодогенерації (а таких поки що
# більшість), різниця «повний мінус розбір» міряє не вартість
# кодогенерації, а шлях до відмови. Тому різницю від'ємною не показуємо і
# читаємо її лише для файлів, які справді збираються.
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
  # GNU date дає наносекунди; якщо ні — секунди з точністю до мілісекунд.
  if date +%s%3N >/dev/null 2>&1; then
    date +%s%3N
  else
    echo $(( $(date +%s) * 1000 ))
  fi
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

total_ms=0
parse_ms=0
files=0
accepted=0

for source in "$corpus"/*.pas; do
  [ -f "$source" ] || continue
  files=$((files + 1))
  best=""
  ok=0
  i=0
  while [ "$i" -lt "$runs" ]; do
    start=$(now_ms)
    if "$kistochka" "$source" >"$work/out" 2>&1; then
      ok=$((ok + 1))
    fi
    end=$(now_ms)
    ms=$((end - start))
    if [ -z "$best" ] || [ "$ms" -lt "$best" ]; then
      best=$ms
    fi
    i=$((i + 1))
  done
  [ "$ok" -gt 0 ] && accepted=$((accepted + 1))
  total_ms=$((total_ms + best))

  best_parse=""
  i=0
  while [ "$i" -lt "$runs" ]; do
    start=$(now_ms)
    "$kistochka" --ast "$source" >"$work/ast" 2>&1 || true
    end=$(now_ms)
    ms=$((end - start))
    if [ -z "$best_parse" ] || [ "$ms" -lt "$best_parse" ]; then
      best_parse=$ms
    fi
    i=$((i + 1))
  done
  parse_ms=$((parse_ms + best_parse))

  echo "$best $(basename "$source")" >>"$work/times"
done

if [ "$files" -eq 0 ]; then
  echo "SKIP: у $corpus немає *.pas"
  exit 0
fi

echo "== Кісточка: корпус $corpus =="
echo "найповільніші файли (найкращий час із $runs прогонів):"
sort -rn "$work/times" | head -5 | while read -r ms name; do
  echo "  $name ${ms} мс"
done

codegen_ms=$((total_ms - parse_ms))
if [ "$codegen_ms" -lt 0 ]; then
  codegen_ms=0
fi
echo "розбір окремо (--ast): ${parse_ms} мс"
echo "кодогенерація як різниця: ${codegen_ms} мс"
echo "CORPUS_BENCH files=$files accepted=$accepted total_ms=$total_ms parse_ms=$parse_ms codegen_ms=$codegen_ms runs=$runs"
echo "::notice title=Кісточка: час на корпусі::$accepted/$files файлів, ${total_ms} мс разом із ${parse_ms} мс на розбір (найкращий із $runs прогонів на файл)"
