#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує ділянку дерева в KOI8-U (RFC 2319, CP 21866) і перевіряє її
# виконанням, а не побайтовістю.
#
# Навіщо: перекодування змінює байти всього тексту ділянки, і робити це
# руками означає забути один файл або зламати один тест. Скрипт робить це
# однаково для будь-якої ділянки й відкочує все, якщо перевірка не пройшла.
#
#   koi8u_convert_area.sh --paths "kernel/src/*.pas kernel/*.pas" \
#                         --tool tools/pascal/koi8u-iconv \
#                         --verify "make -C tools/pascal kistochka-selftest" \
#                         [--apply]
#
# Без --apply — сухий прогін: скільки файлів, скільки байтів зекономиться,
# які файли не перекодовуються. З --apply — перекодовує, міряє, запускає
# --verify; якщо перевірка впала, повертає файли з git і виходить 1.
set -eu

paths=''; tool=''; verify=''; apply=no

while [ $# -gt 0 ]; do
  case "$1" in
    --paths) paths=$2; shift 2 ;;
    --tool) tool=$2; shift 2 ;;
    --verify) verify=$2; shift 2 ;;
    --apply) apply=yes; shift ;;
    *) echo "невідомий аргумент: $1" >&2; exit 64 ;;
  esac
done

[ -n "$paths" ] || { echo "треба --paths" >&2; exit 64; }
[ -n "$tool" ] && [ -x "$tool" ] || { echo "треба --tool із зібраним koi8u-iconv" >&2; exit 64; }
[ -n "$verify" ] || { echo "треба --verify" >&2; exit 64; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

: > "$work/files"
for pattern in $paths; do
  for f in $pattern; do
    [ -f "$f" ] || continue
    LC_ALL=C grep -qP '[\x80-\xFF]' "$f" 2>/dev/null || continue
    echo "$f" >> "$work/files"
  done
done
total_files=$(wc -l < "$work/files" | tr -d ' ')
[ "$total_files" -gt 0 ] || { echo "немає файлів із не-ASCII за шаблонами: $paths"; exit 0; }

before=$(xargs du -cb < "$work/files" 2>/dev/null | tail -1 | cut -f1)

mkdir -p "$work/out"
: > "$work/skipped"
converted=0
while read -r f; do
  key=$(echo "$f" | tr '/' '_')
  if "$tool" --to-koi8u "$f" "$work/out/$key" 2>"$work/err"; then
    converted=$((converted + 1))
  else
    echo "$f: $(cat "$work/err")" >> "$work/skipped"
  fi
done < "$work/files"

after=$before
while read -r f; do
  key=$(echo "$f" | tr '/' '_')
  [ -f "$work/out/$key" ] || continue
  after=$((after - $(wc -c < "$f") + $(wc -c < "$work/out/$key")))
done < "$work/files"

echo "KOI8U_CONVERT_AREA files=$total_files converted=$converted skipped=$(wc -l < "$work/skipped" | tr -d ' ') bytes_before=$before bytes_after=$after saved=$((before - after))"
if [ -s "$work/skipped" ]; then
  echo "--- не перекодовуються (лишаються як є):"
  sed -n '1,10p' "$work/skipped"
fi

[ "$apply" = yes ] || { echo "сухий прогін; щоб застосувати — додай --apply"; exit 0; }

while read -r f; do
  key=$(echo "$f" | tr '/' '_')
  [ -f "$work/out/$key" ] && cp "$work/out/$key" "$f"
done < "$work/files"

echo "--- перевірка виконанням: $verify"
if sh -c "$verify"; then
  echo "OK: ділянка перекодована, перевірка пройшла, зекономлено $((before - after)) байтів"
else
  status=$?
  echo "ПРОВАЛ перевірки (код $status) — повертаю файли з git"
  while read -r f; do
    git checkout -- "$f" 2>/dev/null || true
  done < "$work/files"
  exit 1
fi
