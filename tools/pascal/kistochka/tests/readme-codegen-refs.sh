#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи жив╕ посилання в таблиц╕ "Що кодогенератор уже вм╕╓".
#
# Посилання - номери PR, а не SHA. ╤стор╕я main перепису╓ться (перекодування
# в KOI8-U, cache-покол╕ння), тож прибитий SHA гни╓ за години: ком╕т лиша╓ться
# т╕льки в refs/pull/*/head, а в ╕стор╕╖ його вже нема╓. Номер PR не зм╕ню╓ться
# н╕коли, а зм╕ну за ним знаходимо в ╕стор╕╖ за заголовком ком╕та: "(#2311)" у
# squash-ком╕т╕ або "Merge pull request #2311" у merge-ком╕т╕.
#
# Вартовий ловить мертв╕ посилання: номера нема╓ в ╕стор╕╖ К╕сточки, або рядок
# таблиц╕ без жодного посилання взагал╕.

set -eu

here=$(dirname "$0")
repo=$(cd "$here/../../../.." && pwd)
readme=$here/../README.md
[ -f "$readme" ] || { echo "FAIL: нема╓ $readme"; exit 1; }

# У shallow-клон╕ (CI бере fetch-depth 1) ╕стор╕╖ нема╓, тому перев╕ряти
# посилання марно - це не мертве посилання, а вузький клон.
shallow=0
if [ "$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null || echo false)" = true ]; then
  shallow=1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Рядки таблиц╕: починаються з |, не заголовок, не розд╕льник.
sed -n '/^## Що кодогенератор уже вм╕╓/,/^## /p' "$readme" |
  grep '^|' | grep -v '^| Що ' | grep -v '^|---' >"$work/rows.txt" || true

[ -s "$work/rows.txt" ] || { echo "FAIL: таблиця не знайдена"; exit 1; }

# Один прох╕д ус╕╓╖ ╕стор╕╖: заголовки ком╕т╕в. Шукати треба саме по вс╕й
# ╕стор╕╖, а не по стежц╕ К╕сточки: git log -- <тека> пропуска╓ merge-ком╕ти,
# а половина зм╕н прийшла саме ними ("Merge pull request #2306 from ...").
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
      echo "FAIL: посилання #$r не знайдено в ╕стор╕╖"
      fail=1
      continue
    fi
    # Посилання мусить вести на зм╕ну в сам╕й К╕сточц╕, а не на будь-який
    # ком╕т дерева: ╕накше рядок п╕дкр╕плений чужим ком╕том. --first-parent
    # потр╕бен, щоб merge-ком╕т показав сво╖ файли, а не порожн╕й diff.
    if ! git -C "$repo" show --first-parent --name-only --format= "$hit" |
         grep -q '^tools/pascal/kistochka/'; then
      echo "FAIL: #$r ($hit) не ч╕па╓ tools/pascal/kistochka/"
      fail=1
    fi
  done
done <"$work/rows.txt"

[ "$fail" = 0 ] || exit 1
if [ "$shallow" = 1 ]; then
  echo "README-CODEGEN-REFS-PARTIAL: $count рядк╕в таблиц╕, форма посилань ок (shallow-клон, ╕стор╕ю не перев╕рено)"
else
  echo "README-CODEGEN-REFS-PASS: $count рядк╕в таблиц╕, ус╕ посилання жив╕"
fi
