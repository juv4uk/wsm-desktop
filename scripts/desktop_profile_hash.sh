#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
#
# Хеш стандартного desktop-проф╕лю: SHA-256 в╕д channels/wsm.scm без рядк╕в, що
# ц╕лком складаються з коментаря (;) ╕ без порожн╕х рядк╕в. Так правка тексту
# коментаря не лама╓ гейт, а зм╕на самого проф╕лю (канал╕в, ком╕т╕в, г╕лок) лама╓.
# Коментар у к╕нц╕ рядка з кодом лиша╓ться частиною хеша.
#
# Використання:
#   sh scripts/desktop_profile_hash.sh            # надрукувати хеш
# П╕сля навмисно╖ зм╕ни проф╕лю запиш╕ть новий хеш першим рядком
# contracts/desktop-profile.lock.
set -eu
cd "$(dirname "$0")/.."
digest="$(grep -Ev '^[[:space:]]*(;.*)?$' channels/wsm.scm | tr -d '\r' | sha256sum)"
printf '%s\n' "${digest%% *}"
