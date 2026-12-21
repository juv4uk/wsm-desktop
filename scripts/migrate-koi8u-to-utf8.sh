#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує лише KOI8-U-рядки у відстежуваних текстових файлах.
#
# Кодування визначається окремо для кожного рядка:
#   - валідний UTF-8 зберігається побайтно;
#   - лише не-UTF-8 рядок, який читається як KOI8-U, перекодовується;
#   - невідомий рядок зупиняє міграцію без часткового запису файла.
#
# --verify-index додатково вимагає точного збігу результату зі staged Git blob.
# Тільки після такого збігу робочий файл можна замінити staged UTF-8 вмістом.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

dry=0
verify_index=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run)
      dry=1
      shift
      ;;
    --verify-index)
      verify_index=1
      shift
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "Використання: $0 [--dry-run | --verify-index] [ФАЙЛ ...]" >&2
      exit 2
      ;;
    *)
      break
      ;;
  esac
done

if [ "$dry" -eq 1 ] && [ "$verify_index" -eq 1 ]; then
  echo "MIGRATE_ERROR: --dry-run і --verify-index несумісні" >&2
  exit 2
fi
command -v iconv >/dev/null 2>&1 || {
  echo "MIGRATE_ERROR: потрібен iconv" >&2
  exit 2
}
command -v git >/dev/null 2>&1 || {
  echo "MIGRATE_ERROR: потрібен git" >&2
  exit 2
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
paths="$tmp/paths"
: > "$paths"

if [ "$#" -gt 0 ]; then
  for file do
    git ls-files --error-unmatch -- "$file" >/dev/null 2>&1 || {
      echo "MIGRATE_ERROR: файл не відстежується Git: $file" >&2
      exit 2
    }
    printf '%s\n' "$file" >> "$paths"
  done
else
  git ls-files > "$paths"
fi

# Перекодовує рядки в окремий файл, не торкаючись джерела.
# Повертає 0, якщо був хоча б один KOI8-U-рядок; 1 — якщо файл уже UTF-8;
# 2 — якщо знайдено невідомий рядок.
convert_lines() {
  source_file=$1
  output_file=$2
  line_file="$tmp/line"
  converted_line="$tmp/line.utf8"
  changed=0
  : > "$output_file"

  while :; do
    line=
    if IFS= read -r line; then
      had_newline=1
    elif [ -n "$line" ]; then
      had_newline=0
    else
      break
    fi

    printf '%s' "$line" > "$line_file"
    if iconv -f UTF-8 -t UTF-8 "$line_file" >/dev/null 2>&1; then
      cat "$line_file" >> "$output_file"
    elif iconv -f KOI8-U -t UTF-8 "$line_file" > "$converted_line" 2>/dev/null; then
      cat "$converted_line" >> "$output_file"
      changed=1
    else
      return 2
    fi

    if [ "$had_newline" -eq 1 ]; then
      printf '\n' >> "$output_file"
    fi
  done < "$source_file"

  if [ "$changed" -eq 1 ]; then
    return 0
  fi
  return 1
}

replace_file() {
  source_file=$1
  converted_file=$2
  destination="$source_file.utf8"
  cp "$converted_file" "$destination"
  chmod --reference="$source_file" "$destination"
  mv "$destination" "$source_file"
}

converted=0
binary_skipped=0
unchanged=0
verified=0
failed=0

while IFS= read -r file || [ -n "$file" ]; do
  [ -n "$file" ] || continue
  [ -f "$file" ] || continue

  # NUL у перших 8 КіБ — консервативна ознака бінарного файла.
  if head -c 8192 "$file" | od -An -v -tx1 |
      grep -Eq '(^|[[:space:]])00([[:space:]]|$)'; then
    binary_skipped=$((binary_skipped + 1))
    continue
  fi

  status=0
  convert_lines "$file" "$tmp/converted" || status=$?
  if [ "$status" -eq 2 ]; then
    echo "MIGRATE_ERROR: рядок не є валідним UTF-8 або KOI8-U: $file" >&2
    failed=$((failed + 1))
    continue
  fi

  if [ "$verify_index" -eq 1 ]; then
    if ! git show ":$file" > "$tmp/index-blob" 2>/dev/null; then
      echo "MIGRATE_ERROR: немає staged blob для --verify-index: $file" >&2
      failed=$((failed + 1))
      continue
    fi
    if ! cmp -s "$tmp/converted" "$tmp/index-blob"; then
      echo "MIGRATE_INDEX_MISMATCH: перекодований результат не збігається зі staged blob: $file" >&2
      failed=$((failed + 1))
      continue
    fi
    if ! cmp -s "$tmp/converted" "$file"; then
      replace_file "$file" "$tmp/converted"
      verified=$((verified + 1))
    else
      unchanged=$((unchanged + 1))
    fi
    continue
  fi

  if [ "$status" -eq 1 ]; then
    unchanged=$((unchanged + 1))
    continue
  fi

  if [ "$dry" -eq 1 ]; then
    echo "WOULD CONVERT: $file"
  else
    replace_file "$file" "$tmp/converted"
  fi
  converted=$((converted + 1))
done < "$paths"

if [ "$failed" -gt 0 ]; then
  echo "MIGRATE-KOI8U-UTF8: converted=$converted verified=$verified unchanged=$unchanged binary_skipped=$binary_skipped failed=$failed dry_run=$dry verify_index=$verify_index" >&2
  exit 1
fi

echo "MIGRATE-KOI8U-UTF8: converted=$converted verified=$verified unchanged=$unchanged binary_skipped=$binary_skipped dry_run=$dry verify_index=$verify_index"
