#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет попереджень FPC для ui (issue #1584): CI падає, щойно попереджень
# (Warning/Note/Hint) стає більше, ніж у ui/fpc-warnings-baseline.txt.
#
# Ключ рахунку — файл, вид (Warning/Note/Hint) і текст без координат: рядок
# може переїхати, текст — ні. Менше попереджень перевірку не валить, лише
# друкується: baseline оновлюють окремим комітом, коли справді прибрали
# попередження (--update).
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

# «файл(рядок,стовпець) Вид: текст» -> ключ «файл<US>Вид<US>текст», рахунок
# через табуляцію. US (0x1f) — щоб ключ був одним полем для sort і join.
us=$(printf '\037')
sed -nE "s/^([^(]+)\([0-9]+,[0-9]+\) (Warning|Note|Hint): (.*)\$/\\1${us}\\2${us}\\3/p" \
  "$tmp/out.txt" | LC_ALL=C sort | uniq -c |
  sed -E "s/^ *([0-9]+) (.*)\$/\\2	\\1/" | LC_ALL=C sort > "$tmp/now.txt"

if [ "${1:-}" = "--update" ]; then
  cp "$tmp/now.txt" "$baseline"
  echo "baseline оновлено: $(wc -l < "$baseline") ключів"
  exit 0
fi

[ -f "$baseline" ] || { echo "ПОМИЛКА: немає $baseline" >&2; exit 2; }

tab=$(printf '\t')
grew=0
while IFS= read -r line; do
  key=${line%"$tab"*}
  now=${line##*"$tab"}
  hit=$(grep -F -m1 -e "${key}${tab}" "$baseline" || true)
  if [ -z "$hit" ]; then
    grew=$((grew + 1))
    printf 'НОВЕ ПОПЕРЕДЖЕННЯ (+%s): %s\n' "$now" "$(printf '%s' "$key" | tr "$us" ' ')"
    continue
  fi
  was=${hit##*"$tab"}
  if [ "$now" -gt "$was" ]; then
    grew=$((grew + 1))
    printf 'БІЛЬШЕ ПОПЕРЕДЖЕНЬ (%s -> %s): %s\n' "$was" "$now" \
      "$(printf '%s' "$key" | tr "$us" ' ')"
  fi
done < "$tmp/now.txt"

while IFS= read -r line; do
  key=${line%"$tab"*}
  if ! grep -qF -m1 -e "${key}${tab}" "$tmp/now.txt"; then
    printf 'зникло: %s\n' "$(printf '%s' "$key" | tr "$us" ' ')"
  fi
done < "$baseline"

if [ "$grew" -gt 0 ]; then
  echo "ПОМИЛКА: попереджень побільшало ($grew) — прибери нове або поясни в #1584" >&2
  exit 1
fi
echo "попереджень не побільшало"
