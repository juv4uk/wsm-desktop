#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує джерела репозиторію з KOI8-U (RFC 2319, CP21866) у UTF-8.
#
# Навіщо окремий скрипт, а не разова команда: міграція має бути повторюваною і
# перевірюваною. Скрипт не вгадує кодування — він зберігає UTF-8-рядки й
# перекодовує лише рядки, які не читаються як UTF-8, але читаються як KOI8-U.
#
# Чого скрипт НЕ робить: не чіпає бінарні файли, не змінює директиви
# {$CODEPAGE 21866} (це окремий крок, бо вимагає рішення про рядки під час
# роботи), не комітить і не перевіряє, що проєкт збирається.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

dry=0
verify_index=0
files=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1 ;;
    --verify-index) verify_index=1 ;;
    --) shift; files="$files $*"; break ;;
    *) files="$files $1" ;;
  esac
  shift
done
if [ -n "$files" ]; then
  set -- $files
else
  set -- $(git ls-files)
fi

converted=0
skipped_binary=0

write_line() {
  line=$1
  newline=$2
  case "$line" in
    *[![:print:]]*) ;;
    *)
      printf '%s' "$line" >> "$output"
      if [ "$newline" -eq 1 ]; then printf '\n' >> "$output"; fi
      return 0
      ;;
  esac
  if printf '%s' "$line" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
    printf '%s' "$line" >> "$output"
  elif printf '%s' "$line" | iconv -f KOI8-U -t UTF-8 >/dev/null 2>&1; then
    printf '%s' "$line" | iconv -f KOI8-U -t UTF-8 >> "$output"
    file_converted=1
  else
    return 1
  fi
  if [ "$newline" -eq 1 ]; then
    printf '\n' >> "$output"
  fi
}

convert_mixed_file() {
  input=$1
  output=$2
  file_converted=0
  line=''
  : > "$output"
  while IFS= read -r line; do
    write_line "$line" 1 || return 1
  done < "$input"
  if [ -n "$line" ]; then
    write_line "$line" 0 || return 1
  fi
  [ "$file_converted" -eq 1 ]
}

for file do
  [ -f "$file" ] || continue
  # Бінарні пропускаємо: NUL у перших 8 КіБ.
  if head -c 8192 "$file" | od -An -c | grep -q '\\0'; then
    skipped_binary=$((skipped_binary + 1))
    continue
  fi
  # Уже UTF-8 (або чистий ASCII) — не чіпаємо.
  if iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
    continue
  fi
  if [ "$dry" -eq 1 ]; then
    echo "WOULD CONVERT: $file"
  else
    output="$file.utf8"
    if [ "$verify_index" -eq 1 ] &&
       iconv -f KOI8-U -t UTF-8 "$file" > "$output" 2>/dev/null &&
       git cat-file blob ":$file" | cmp -s - "$output"; then
      file_converted=1
    else
      if ! convert_mixed_file "$file" "$output"; then
        rm -f "$output"
        echo "SKIP (є рядки, що не читаються як UTF-8 або KOI8-U): $file" >&2
        continue
      fi
      if [ "$verify_index" -eq 1 ] && ! git cat-file blob ":$file" | cmp -s - "$output"; then
        rm -f "$output"
        echo "SKIP (перекодований текст не збігається з Git index): $file" >&2
        continue
      fi
    fi
    # Режим мусить пережити перекодування: mv з теки створює файл із 0644 і
    # з'їдає +x, а на цьому вже падав CI (exit 126 на install-fpc-package.sh).
    chmod --reference="$file" "$file.utf8"
    mv "$file.utf8" "$file"
  fi
  converted=$((converted + 1))
done

echo "MIGRATE-KOI8U-UTF8: converted=$converted binary_skipped=$skipped_binary dry_run=$dry"
