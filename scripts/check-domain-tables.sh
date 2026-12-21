#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевірка таблиць доменів SENS проти правил FPC-завантажувача wsm-domain.
#
#   scripts/check-domain-tables.sh /шлях/до/sens/lib/domains
#
# Питання: чи прийме `LoadDomainTable` з wsm-lazarus/src/wsm.domain.pas
# таблицю dN.lisp без змін. Правила взяті з ValidateWholeDomainSyntax:
#  1. рівно 2^Width рядків;
#  2. ключ — рівно Width символів, лише 0/1, без повторів;
#  3. шість колонок у порядку ук / укр / san / en / LISP / sym;
#  4. завантажувач приймає лише Width 1..10.
#
# Це структурна перевірка тексту, а не прогін FPC: компілятора тут немає.

set -eu
LC_ALL=C
export LC_ALL

dir="${1:-}"
if [ -z "$dir" ] || [ ! -d "$dir" ]; then
    echo "usage: $0 <тека з d1.lisp … d11.lisp>" >&2
    exit 2
fi

bad=0
checked=0

for file in "$dir"/d*.lisp; do
    [ -f "$file" ] || continue
    name=$(basename "$file" .lisp)
    width=${name#d}

    case "$width" in
        ''|*[!0-9]*) echo "SKIP $name — ширина не число"; continue ;;
    esac

    if [ "$width" -lt 1 ] || [ "$width" -gt 10 ]; then
        echo "SKIP $name — ширина $width поза межами FPC (1..10)"
        continue
    fi

    expected=$((1 << width))
    checked=$((checked + 1))

    result=$(awk -v w="$width" -v want="$expected" '
        BEGIN { rows = 0; dup = 0; badkey = 0; badcol = 0 }
        /^  \(/ {
            rows++
            line = $0
            sub(/^  \(/, "", line)
            key = substr(line, 1, w)
            if (length(key) != w || key ~ /[^01]/) badkey++
            if (seen[key]++) dup++
            rest = line
            n = split("ук укр san en LISP sym", cols, " ")
            pos = 0
            for (i = 1; i <= n; i++) {
                idx = index(rest, " (" cols[i] " ")
                if (idx == 0 || idx < pos) { badcol++; break }
                pos = idx
            }
        }
        END {
            if (rows != want)  printf "рядків %d, треба %d\n", rows, want
            if (badkey)        printf "ключів невірної ширини: %d\n", badkey
            if (dup)           printf "повторів ключа: %d\n", dup
            if (badcol)        printf "рядків із порушеним порядком колонок: %d\n", badcol
        }
    ' "$file")

    if [ -n "$result" ]; then
        echo "FAIL $name (ширина $width)"
        printf '%s\n' "$result" | sed 's/^/       /'
        bad=$((bad + 1))
    else
        echo "OK   $name (ширина $width, $expected рядків, колонки на місці)"
    fi
done

if [ "$checked" -eq 0 ]; then
    echo "FAIL: у $dir не знайдено жодної таблиці dN.lisp" >&2
    exit 1
fi

if [ "$bad" -gt 0 ]; then
    echo "FAIL: $bad з $checked таблиць не пройшли структурну перевірку" >&2
    exit 1
fi

echo "OK: придатні для FPC-завантажувача — $checked"
