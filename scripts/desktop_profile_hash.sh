#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Хеш стандартного desktop-профілю: SHA-256 від channels/wsm.scm без рядків, що
# цілком складаються з коментаря (;) і без порожніх рядків. Так правка тексту
# коментаря не ламає гейт, а зміна самого профілю (каналів, комітів, гілок) ламає.
# Коментар у кінці рядка з кодом лишається частиною хеша.
#
# Використання:
#   sh scripts/desktop_profile_hash.sh            # надрукувати хеш
# Після навмисної зміни профілю запишіть новий хеш першим рядком
# contracts/desktop-profile.lock.
set -eu
cd "$(dirname "$0")/.."
digest="$(grep -Ev '^[[:space:]]*(;.*)?$' channels/wsm.scm | tr -d '\r' | sha256sum)"
printf '%s\n' "${digest%% *}"
