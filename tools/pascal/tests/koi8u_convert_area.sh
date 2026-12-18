#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує ділянку дерева в KOI8-U (RFC 2319, CP 21866) і перевіряє її
# виконанням, а не побайтовістю.
#
# Перед --apply скрипт вимагає чистих tracked-файлів, зберігає їхні точні
# початкові байти й права, а під час помилки/переривання відновлює саме ці
# копії. Ніколи не використовує git checkout/reset для відкату.
#
#   koi8u_convert_area.sh --paths "kernel/src/*.pas kernel/*.pas" \
#                         --tool tools/pascal/koi8u-iconv \
#                         --verify "make -C tools/pascal kistochka-selftest" \
#                         [--apply]
#
# Без --apply — сухий прогін. Якщо хоча б один файл не представний у KOI8-U,
# --apply відмовляється від усієї ділянки: частковий перехід не маскується.
set -eu

paths=''; tool=''; verify=''; apply=no

while [ $# -gt 0 ]; do
  case "$1" in
    --paths) [ $# -ge 2 ] || exit 64; paths=$2; shift 2 ;;
    --tool) [ $# -ge 2 ] || exit 64; tool=$2; shift 2 ;;
    --verify) [ $# -ge 2 ] || exit 64; verify=$2; shift 2 ;;
    --apply) apply=yes; shift ;;
    *) echo "невідомий аргумент: $1" >&2; exit 64 ;;
  esac
done

[ -n "$paths" ] || { echo "треба --paths" >&2; exit 64; }
[ -n "$tool" ] && [ -x "$tool" ] || { echo "треба --tool із зібраним koi8u-iconv" >&2; exit 64; }
[ -n "$verify" ] || { echo "треба --verify" >&2; exit 64; }

work=$(mktemp -d)
applied=no
committed=no

restore_originals() {
  [ "$applied" = yes ] || return 0
  [ "$committed" = no ] || return 0
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    backup="$work/backup/$f"
    [ -f "$backup" ] || continue
    tmp="$f.koi8u-restore.$$"
    cp -p "$backup" "$tmp"
    mv -f "$tmp" "$f"
  done < "$work/files"
}

cleanup() {
  status=$?
  restore_originals || status=1
  rm -rf "$work"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

: > "$work/files"
for pattern in $paths; do
  for f in $pattern; do
    [ -f "$f" ] || continue
    LC_ALL=C grep -qP '[\x80-\xFF]' "$f" 2>/dev/null || continue
    printf '%s\n' "$f" >> "$work/files"
  done
done
sort -u "$work/files" -o "$work/files"

total_files=$(wc -l < "$work/files" | tr -d ' ')
[ "$total_files" -gt 0 ] || { echo "немає файлів із не-ASCII за шаблонами: $paths"; exit 0; }

# Fail closed: never overwrite untracked, staged, or locally modified files.
while IFS= read -r f; do
  [ -n "$f" ] || continue
  git ls-files --error-unmatch -- "$f" >/dev/null 2>&1 || {
    echo "відмова: файл не відстежується git: $f" >&2
    exit 1
  }
  if [ -n "$(git status --porcelain -- "$f")" ]; then
    echo "відмова: файл має локальні staged/unstaged зміни: $f" >&2
    exit 1
  fi
done < "$work/files"

mkdir -p "$work/out" "$work/backup"
: > "$work/skipped"
before=0
after=0
converted=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  mkdir -p "$work/out/$(dirname "$f")"
  if "$tool" --to-koi8u "$f" "$work/out/$f" 2>"$work/err"; then
    converted=$((converted + 1))
    old_size=$(wc -c < "$f" | tr -d ' ')
    new_size=$(wc -c < "$work/out/$f" | tr -d ' ')
    before=$((before + old_size))
    after=$((after + new_size))
  else
    printf '%s: %s\n' "$f" "$(cat "$work/err")" >> "$work/skipped"
  fi
done < "$work/files"

skipped=$(wc -l < "$work/skipped" | tr -d ' ')
echo "KOI8U_CONVERT_AREA files=$total_files converted=$converted skipped=$skipped bytes_before=$before bytes_after=$after saved=$((before - after))"
if [ -s "$work/skipped" ]; then
  echo "--- не перекодовуються (усю ділянку залишено без змін):"
  cat "$work/skipped"
  [ "$apply" = no ] || {
    echo "відмова --apply: спочатку усуньте непредставні символи або вилучіть файли з ділянки" >&2
    exit 1
  }
fi

[ "$apply" = yes ] || { echo "сухий прогін; щоб застосувати — додай --apply"; exit 0; }
[ "$skipped" -eq 0 ] || exit 1

# Back up every exact original file before the first write.
while IFS= read -r f; do
  [ -n "$f" ] || continue
  mkdir -p "$work/backup/$(dirname "$f")"
  cp -p "$f" "$work/backup/$f"
done < "$work/files"

applied=yes
while IFS= read -r f; do
  [ -n "$f" ] || continue
  # Copy original metadata first; replacing its contents preserves mode.
  tmp="$f.koi8u-new.$$"
  cp -p "$f" "$tmp"
  cat "$work/out/$f" > "$tmp"
  mv -f "$tmp" "$f"
done < "$work/files"

echo "--- перевірка виконанням: $verify"
if sh -c "$verify"; then
  committed=yes
  echo "OK: ділянку перекодовано, перевірка пройшла; зекономлено $((before - after)) байтів"
else
  status=$?
  echo "ПРОВАЛ перевірки (код $status) — відновлюю точні копії файлів" >&2
  exit 1
fi
