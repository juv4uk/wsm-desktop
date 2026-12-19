#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Сторож: у дерев╕ не ма╓ бути назв рос╕йсько╖ кодово╖ таблиц╕ (вказ╕вка власника).
#
# Назви збираються з частин через printf, щоб сам сторож ╖х не м╕стив: файл,
# який шука╓ заборонене слово, не ма╓ права його показати. ╤накше перев╕рка
# знаходила б сама себе, ╕ дерево не стало б чистим н╕коли.
#
# ╢дина таблиця, яку ми трима╓мо, - KOI8-U (RFC 2319, CP21866).
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

latin_r=$(printf '\162')

# koi8 + необов'язковий розд╕льник + r. Дал╕ не перев╕ря╓мо: жодного
# законного слова, яке почина╓ться так, у дерев╕ нема╓, а KOI8-U п╕д шаблон
# не п╕дпада╓ (п╕сля розд╕льника там u, а не r).
pattern="koi8[-_ ]?${latin_r}"

found=''
if found=$(LC_ALL=C git grep -ilE "$pattern" -- . 2>/dev/null); then
  :
fi

if [ -n "$found" ]; then
  printf 'KOI8U_NAMES_FAIL: matching tracked files\n' >&2
  printf '%s\\n' "$found" | sed -n '1,20p' >&2
  exit 1
fi

echo KOI8U_NAMES_PASS
