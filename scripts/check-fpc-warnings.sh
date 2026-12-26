#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет попереджень FPC для ui (issue #1584): CI падає, щойно попереджень
# (Warning/Note/Hint) стає більше, ніж у ui/fpc-warnings-baseline.txt.
#
# Ключ рахунку — файл, вид (Warning/Note/Hint) і текст без координат: рядок
# може переїхати, текст — ні. Зменшення не валить перевірку, лише друкується:
# baseline оновлюють окремим комітом, коли справді прибрали попередження.
#
# Використання:
#   sh scripts/check-fpc-warnings.sh            перевірити
#   sh scripts/check-fpc-warnings.sh --update   переписати baseline
set -eu
LC_ALL=C; export LC_ALL

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
baseline=ui/fpc-warnings-baseline.txt
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fpc -B -Mobjfpc -Sh -O2 -vewn -FU"$tmp" -Fuui/src -Futools/pascal \
  -Futools/pascal/kistochka -o"$tmp/vyshnia" ui/src/vyshnia_m0.lpr \
  > "$tmp/out.txt" 2>&1 || {
  echo "ПОМИЛКА: збірка ui не вдалася" >&2
  tail -n 20 "$tmp/out.txt" >&2
  exit 2
}

# «файл(рядок,стовпець) Вид: текст» -> «файл<TAB>Вид<TAB>текст»
sed -nE 's/^([^(]+)\([0-9]+,[0-9]+\) (Warning|Note|Hint): (.*)$/\1	\2	\3/p' \
  "$tmp/out.txt" | sort | uniq -c |
  awk '{ c = $1; $1 = ""; sub(/^ /, ""); printf "%s\t%s\n", c, $0 }' |
  sort -t "$(printf '\t')" -k2,2 -k3,3 -k4,4 > "$tmp/now.txt"

if [ "${1:-}" = "--update" ]; then
  cp "$tmp/now.txt" "$baseline"
  echo "baseline оновлено: $(wc -l < "$baseline") ключів"
  exit 0
fi

[ -f "$baseline" ] || { echo "ПОМИЛКА: немає $baseline" >&2; exit 2; }

awk -F '\t' '
  NR == FNR { base[$2 FS $3 FS $4] = $1 + 0; next }
  {
    key = $2 FS $3 FS $4
    if ($1 + 0 > base[key] + 0)
      printf "НОВЕ ПОПЕРЕДЖЕННЯ (+%d): %s (%s) %s\n", $1 - base[key], $2, $3, $4
    if ($1 + 0 < base[key] + 0)
      printf "менше на %d: %s (%s) %s\n", base[key] - $1, $2, $3, $4
    seen[key] = 1
    grew = grew + ($1 + 0 > base[key] + 0)
  }
  END {
    for (k in base) if (!(k in seen)) printf "зникло: %s\n", k
    if (grew > 0) { printf "ПОМИЛКА: попереджень побільшало на %d ключ(і) — прибери нове або поясни в #1584\n", grew > "/dev/stderr"; exit 1 }
    print "попереджень не побільшало"
  }
' "$baseline" "$tmp/now.txt"
