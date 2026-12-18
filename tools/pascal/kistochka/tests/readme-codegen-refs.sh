#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи живі посилання в таблиці «Що кодогенератор уже вміє».
#
# Таблиця обіцяє, що кожен рядок можна перевірити через git show. Цей
# вартовий ловить мертві посилання: SHA, якого немає в історії, або
# рядок таблиці без жодного посилання взагалі.

set -eu

here=$(dirname "$0")
repo=$(cd "$here/../../../.." && pwd)
readme=$here/../README.md
[ -f "$readme" ] || { echo "FAIL: немає $readme"; exit 1; }

# У shallow-клоні (CI бере fetch-depth 1) старих SHA просто немає в історії,
# тому перевіряти їхнє існування марно — це не мертве посилання, а вузький клон.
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

fail=0
count=0
while IFS= read -r row; do
  count=$((count + 1))
  refs=$(printf '%s' "$row" | grep -oE '`[0-9a-f]{7,40}`' | tr -d '`' || true)
  if [ -z "$refs" ]; then
    echo "FAIL: рядок без жодного посилання: $row"
    fail=1
    continue
  fi
  [ "$shallow" = 0 ] || continue
  for r in $refs; do
    if ! git -C "$repo" cat-file -e "$r^{commit}" 2>/dev/null; then
      echo "FAIL: посилання $r не існує в історії"
      fail=1
      continue
    fi
    # Посилання мусить вести на зміну в самій Кісточці, а не на будь-який
    # коміт дерева: інакше рядок таблиці підкріплений чужим комітом і
    # перевірити його через git show не вийде.
    if ! git -C "$repo" show --name-only --format= "$r" |
         grep -qE '^tools/pascal/kistochka/'; then
      echo "FAIL: $r не чіпає tools/pascal/kistochka/"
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
