#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Прибирає джерела Microsoft зі списку apt перед `apt-get update`.
#
# Навіщо: GitHub дає Ubuntu-раннеру образ, у якому вже прописаний
# packages.microsoft.com. Він не має до нас жодного відношення - FPC ми
# ставимо з власного пакета - але `apt-get update` обходить УСІ джерела
# і падає з кодом 100, якщо хоч одне відповіло помилкою. CDN Microsoft
# регулярно віддає 403 на адреси хмарних раннерів, і крок умирає ще до
# того, як запуститься наш код. У лозі це виглядає як "зламалася збірка".
#
# Скрипт ідемпотентний: якщо джерел немає - нічого не робить.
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
  echo "apt-drop-microsoft: джерел Microsoft немає - нічого робити"
fi
