#!/bin/sh
# UTF-8, а не C: джерела в UTF-8,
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
  refs=$(printf '%s' "$row" | sed 's/`[^`]*`//g' | grep -oE '#[0-9]+' | tr -d '#' || true)
  if [ -z "$refs" ]; then
    echo "FAIL: рядок без жодного посилання: $row"
    fail=1
    continue
  fi
  [ "$shallow" = 0 ] || continue
  for r in $refs; do
    hit=
    candidates=$work/candidates.$r.txt
    # Один номер задачі може з'являтися в комітах різних частин дерева.
    # Беремо перший із них, який справді змінює Кісточку, а не просто
    # найновіший однойменний коміт стороннього модуля.
    for marker in "(#$r)" "Merge pull request #$r"; do
      grep -F "$marker" "$work/log.txt" >"$candidates" || true
      while IFS=' ' read -r candidate subject; do
        [ -n "$candidate" ] || continue
        if git -C "$repo" show --first-parent --name-only --format= "$candidate" |
           grep -q '^tools/pascal/kistochka/'; then
          hit=$candidate
          break
        fi
      done <"$candidates"
      [ -n "$hit" ] && break
    done
    if [ -z "$hit" ]; then
      if grep -Fq "(#$r)" "$work/log.txt" ||
         grep -Fq "Merge pull request #$r" "$work/log.txt"; then
        echo "FAIL: посилання #$r є в історії, але жоден відповідний коміт не змінює tools/pascal/kistochka/"
      else
        echo "FAIL: посилання #$r не знайдено в історії"
      fi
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
