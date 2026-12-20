#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Зворотне перекодування: KOI8-U -> UTF-8, коли зовн╕шньому ╕нструментов╕
# потр╕бен Unicode (веб-перегляд, редактор, чужий парсер, обм╕н файлом).
#
# Напрямок у репозитор╕╖ - KOI8-U, ╕ в╕н лиша╓ться незм╕нним: цей скрипт н╕чого
# не перекодову╓ на м╕сц╕, щоб не зламати гвард check-koi8u-push.sh. В╕н або
# друку╓ UTF-8 у stdout, або склада╓ UTF-8-дв╕йник дерева в окремий каталог.
#
# Що НЕ в╕дновлю╓ться: koi8u-convert.sh п╕д час прямого перекодування зам╕ню╓
# символи, яких KOI8-U не ма╓ (лапки-ялинки -> ~, довге тире -> -, три крапки -> ...). Ц╕ зам╕ни вже
# зроблен╕ в байтах джерела, тому зворотний шлях поверта╓ KOI8-U-символи, а не
# ориг╕нальну типограф╕ку. Решта - точкове в╕дображення байт у код.
#
# Використання:
#   sh scripts/koi8u-to-utf8.sh ФАЙЛ                 # UTF-8 у stdout
#   sh scripts/koi8u-to-utf8.sh --out КАТАЛОГ [шлях] # дв╕йник дерева в UTF-8
#   без шлях╕в --out бере вс╕ в╕дстежен╕ текстов╕ джерела
#
# Код виходу: 0 - усп╕х, 1 - ╓ файли, як╕ не вдалося прочитати як KOI8-U.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

out=
if [ "${1:-}" = "--out" ]; then
  [ "$#" -ge 2 ] || { echo 'ПОМИЛКА: --out потребу╓ каталогу' >&2; exit 2; }
  out=$2
  shift 2
fi

if [ -z "$out" ]; then
  [ "$#" -eq 1 ] || { echo 'ПОМИЛКА: без --out приймаю р╕вно один файл (UTF-8 у stdout)' >&2; exit 2; }
  [ -f "$1" ] || { echo "ПОМИЛКА: нема╓ файлу $1" >&2; exit 2; }
  iconv -f KOI8-U -t UTF-8 -- "$1"
  exit 0
fi

if [ "$#" -gt 0 ]; then
  files=$(git ls-files -- "$@")
else
  files=$(git ls-files '*.pas' '*.lpr' '*.pp' '*.inc' '*.sh' '*.md' '*.txt' '*.yml' '*.yaml' '*.json' '*.tsv' '*.ld')
fi

mkdir -p "$out"
ok=0
skipped=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  [ -f "$f" ] || continue
  mkdir -p "$out/$(dirname "$f")"
  if iconv -f KOI8-U -t UTF-8 < "$f" > "$out/$f" 2>/dev/null; then
    ok=$((ok + 1))
  else
    rm -f "$out/$f"
    printf 'ПРОПУЩЕНО (не KOI8-U): %s\n' "$f" >&2
    skipped=$((skipped + 1))
  fi
done <<EOF
$files
EOF

printf 'KOI8U_TO_UTF8 перекодовано=%d пропущено=%d каталог=%s\n' "$ok" "$skipped" "$out"
[ "$skipped" -eq 0 ] || exit 1
