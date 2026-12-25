#!/bin/sh
# Байти, а не локаль: збіги рахуються однаково на будь-якій машині.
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
