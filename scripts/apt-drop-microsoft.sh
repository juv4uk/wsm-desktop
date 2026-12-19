#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
#
# Прибира╓ джерела Microsoft з╕ списку apt перед `apt-get update`.
#
# Нав╕що: GitHub да╓ Ubuntu-раннеру образ, у якому вже прописаний
# packages.microsoft.com. В╕н не ма╓ до нас жодного в╕дношення - FPC ми
# ставимо з власного пакета - але `apt-get update` обходить УС╤ джерела
# ╕ пада╓ з кодом 100, якщо хоч одне в╕дпов╕ло помилкою. CDN Microsoft
# регулярно в╕дда╓ 403 на адреси хмарних раннер╕в, ╕ крок умира╓ ще до
# того, як запуститься наш код. У лоз╕ це вигляда╓ як 'зламалася зб╕рка'.
#
# Скрипт ╕демпотентний: якщо джерел нема╓ - н╕чого не робить.
set -euo pipefail

dropped=0
for f in /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
  [[ -e "$f" ]] || continue
  if grep -qE 'packages\.microsoft\.com|packages\.microsoft\.com/prod|azure' "$f" 2>/dev/null; then
    sudo rm -f "$f"
    echo "apt-drop-microsoft: прибрано $f"
    dropped=$((dropped + 1))
  fi
done

if [[ "$dropped" -eq 0 ]]; then
  echo "apt-drop-microsoft: джерел Microsoft нема╓ - н╕чого робити"
fi
