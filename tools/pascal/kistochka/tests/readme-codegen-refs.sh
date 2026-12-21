#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи живі посилання в таблиці "Що кодогенератор уже вміє".
#
# Посилання - номери PR, а не SHA. Історія main переписується (перекодування
# в KOI8-U, cache-покоління), тож прибитий SHA гниє за години: коміт лишається
# тільки в refs/pull/*/head, а в історії його вже немає. Номер PR не змінюється
# ніколи, а зміну за ним знаходимо в історії за заголовком коміта: "(#2311)" у
# squash-коміті або "Merge pull request #2311" у merge-коміті.
#
# Вартовий ловить мертві посилання: номера немає в історії Кісточки, або рядок
# таблиці без жодного посилання взагалі.

set -eu

here=$(dirname "$0")
repo=$(cd "$here/../../../.." && pwd)
readme=$here/../README.md
[ -f "$readme" ] || { echo "FAIL: немає $readme"; exit 1; }

# У shallow-клоні (CI бере fetch-depth 1) історії немає, тому перевіряти
# посилання марно - це не мертве посилання, а вузький клон.
shallow=0
if [ "$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null || echo false)" = true ]; then
  shallow=1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Рядки таблиці: починаються з |, не заголовок, не роздільник.
sed -n '/^## Що кодогенератор уже вміє/,/^## /p' "$readme" |
  grep '^|' | grep -v '^| Що ' | grep -v '^|---' >"$work/rows.txt" || true

[ -s "$work/rows.txt" ] || { echo "FAIL: таблиця не знайдена"; exit 1; }

# Один прохід усієї історії: заголовки комітів. Шукати треба саме по всій
# історії, а не по стежці Кісточки: git log -- <тека> пропускає merge-коміти,
# а половина змін прийшла саме ними ("Merge pull request #2306 from ...").
git -C "$repo" log --format='%H %s' >"$work/log.txt" 2>/dev/null || true

fail=0
count=0
while IFS= read -r row; do
  count=$((count + 1))
  refs=$(printf '%s' "$row" | grep -oE '#[0-9]+' | tr -d '#' || true)
  if [ -z "$refs" ]; then
    echo "FAIL: рядок без жодного посилання: $row"
    fail=1
    continue
  fi
  [ "$shallow" = 0 ] || continue
  for r in $refs; do
    hit=$(grep -F "(#$r)" "$work/log.txt" | head -1 | cut -d' ' -f1 || true)
    if [ -z "$hit" ]; then
      hit=$(grep -F "Merge pull request #$r" "$work/log.txt" | head -1 | cut -d' ' -f1 || true)
    fi
    if [ -z "$hit" ]; then
      echo "FAIL: посилання #$r не знайдено в історії"
      fail=1
      continue
    fi
    # Посилання мусить вести на зміну в самій Кісточці, а не на будь-який
    # коміт дерева: інакше рядок підкріплений чужим комітом. --first-parent
    # потрібен, щоб merge-коміт показав свої файли, а не порожній diff.
    if ! git -C "$repo" show --first-parent --name-only --format= "$hit" |
         grep -q '^tools/pascal/kistochka/'; then
      echo "FAIL: #$r ($hit) не чіпає tools/pascal/kistochka/"
      fail=1
    fi
  done
done <"$work/rows.txt"

[ "$fail" = 0 ] || exit 1
if [ "$shallow" = 1 ]; then
  echo "README-CODEGEN-REFS-PARTIAL: $count рядків таблиці, форма посилань ок (shallow-клон, історію не перевірено)"
else
  echo "README-CODEGEN-REFS-PASS: $count рядків таблиці, усі посилання живі"
fi
