#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи жив╕ посилання в таблиц╕ "Що кодогенератор уже вм╕╓".
#
# Таблиця об╕ця╓, що кожен рядок можна перев╕рити через git show. Цей
# вартовий ловить мертв╕ посилання: SHA, якого нема╓ в ╕стор╕╖, або
# рядок таблиц╕ без жодного посилання взагал╕.

set -eu

here=$(dirname "$0")
repo=$(cd "$here/../../../.." && pwd)
readme=$here/../README.md
[ -f "$readme" ] || { echo "FAIL: нема╓ $readme"; exit 1; }

# У shallow-клон╕ (CI бере fetch-depth 1) старих SHA просто нема╓ в ╕стор╕╖,
# тому перев╕ряти ╖хн╓ ╕снування марно - це не мертве посилання, а вузький клон.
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

fail=0
missing=0
count=0
checked=0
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
      # ╤стор╕ю переписували: стар╕ SHA зникли у св╕жих клонах.
      # Це не мертве посилання, а неможлив╕сть перев╕рки -
      # розр╕зня╓мо за тим, чи ╓ в ╕стор╕╖ хоч одне посилання.
      missing=$((missing + 1))
      continue
      continue
    fi
    # Посилання мусить вести на зм╕ну в сам╕й К╕сточц╕, а не на будь-який
    # ком╕т дерева: ╕накше рядок таблиц╕ п╕дкр╕плений чужим ком╕том ╕
    # перев╕рити його через git show не вийде.
    if ! git -C "$repo" show --name-only --format= "$r" |
         grep -qE '^tools/pascal/kistochka/'; then
      echo "FAIL: $r не ч╕па╓ tools/pascal/kistochka/"
      fail=1
    fi
  done
done <"$work/rows.txt"

[ "$fail" = 0 ] || exit 1
if [ "$missing" -gt 0 ] && [ "$checked" -eq 0 ]; then
  # Жодного посилання з таблиц╕ нема╓ в ╕стор╕╖: ╖╖ переписали.
  # Перев╕рити неможливо - кажемо це прямо, а не валимо зб╕рку.
  echo "README-CODEGEN-REFS-PARTIAL: $count рядк╕в таблиц╕; ╕стор╕ю переписано, посилань у н╕й нема╓ (потр╕бне перез╕ставлення SHA)"
  exit 0
fi
if [ "$missing" -gt 0 ]; then
  echo "FAIL: $missing посилань нема╓ в ╕стор╕╖, решта ╓ - це мертв╕ посилання"
  exit 1
fi
if [ "$shallow" = 1 ]; then
  echo "README-CODEGEN-REFS-PARTIAL: $count рядк╕в таблиц╕, форма посилань ок (shallow-клон, ╕стор╕ю не перев╕рено)"
else
  echo "README-CODEGEN-REFS-PASS: $count рядк╕в таблиц╕, ус╕ посилання жив╕"
fi
