#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перекодовує KOI8-U (RFC 2319, CP21866) у UTF-8, не змінюючи вже UTF-8 рядки.
#
# Мішані джерела обробляються построково: валідні UTF-8 рядки копіюються
# побайтно, не-UTF-8 рядки конвертуються з KOI8-U. Якщо рядок не читається
# ні як UTF-8, ні як KOI8-U, файл не змінюється взагалі.
#
# Режими:
#   без аргументів          усі відстежувані Git файли;
#   --dry-run               показати файли, що потребують конвертації;
#   --verify-index PATH     конвертувати PATH лише якщо результат побайтно
#                           збігається з уже staged blob у Git index.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

dry=0
verify_index=0
verify_path=
case "${1:-}" in
  "")
    [ "$#" -eq 0 ] || exit 2
    ;;
  --dry-run)
    [ "$#" -eq 1 ] || { echo "usage: $0 [--dry-run | --verify-index PATH]" >&2; exit 2; }
    dry=1
    ;;
  --verify-index)
    [ "$#" -eq 2 ] || { echo "usage: $0 [--dry-run | --verify-index PATH]" >&2; exit 2; }
    verify_index=1
    verify_path=$2
    git ls-files --error-unmatch -- "$verify_path" >/dev/null 2>&1 || {
      echo "MIGRATE-KOI8U-UTF8_FAIL: PATH is not tracked in the Git index: $verify_path" >&2
      exit 2
    }
    ;;
  *)
    echo "usage: $0 [--dry-run | --verify-index PATH]" >&2
    exit 2
    ;;
esac

file_list=$(mktemp)
current_tmp=
index_tmp=
cleanup() {
  [ -z "$current_tmp" ] || rm -f -- "$current_tmp"
  [ -z "$index_tmp" ] || rm -f -- "$index_tmp"
  rm -f -- "$file_list"
}
trap cleanup EXIT HUP INT TERM

if [ "$verify_index" -eq 1 ]; then
  printf '%s\n' "$verify_path" > "$file_list"
else
  git ls-files > "$file_list"
fi

converted=0
skipped_binary=0
skipped_unknown=0

while IFS= read -r file || [ -n "$file" ]; do
  [ -f "$file" ] || continue

  # Бінарні пропускаємо: NUL у перших 8 КіБ.
  if head -c 8192 "$file" | od -An -tx1 -v | grep -Eq '(^|[[:space:]])00([[:space:]]|$)'; then
    skipped_binary=$((skipped_binary + 1))
    continue
  fi

  current_tmp=$(mktemp "${file}.utf8.XXXXXX")
  file_converted=0
  bad_line=0
  line_no=0

  # read зберігає CR у CRLF та дає обробити останній рядок без LF.
  while :; do
    line=
    if IFS= read -r line; then
      has_newline=1
    else
      has_newline=0
      [ -n "$line" ] || break
    fi
    line_no=$((line_no + 1))

    # Валідний UTF-8 (включно з ASCII) копіюємо без декодування/кодування.
    if printf '%s' "$line" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
      printf '%s' "$line" >> "$current_tmp"
    # Інакше пробуємо конвертувати лише цей рядок із KOI8-U.
    elif printf '%s' "$line" | iconv -f KOI8-U -t UTF-8 >> "$current_tmp" 2>/dev/null; then
      file_converted=$((file_converted + 1))
    else
      bad_line=$line_no
      break
    fi

    if [ "$has_newline" -eq 1 ]; then
      printf '\n' >> "$current_tmp"
    fi
  done < "$file"

  if [ "$bad_line" -ne 0 ]; then
    echo "SKIP (рядок не є ні UTF-8, ні KOI8-U): $file:$bad_line" >&2
    skipped_unknown=$((skipped_unknown + 1))
    rm -f -- "$current_tmp"
    current_tmp=
    continue
  fi

  if [ "$file_converted" -eq 0 ]; then
    rm -f -- "$current_tmp"
    current_tmp=
    continue
  fi

  if [ "$dry" -eq 1 ]; then
    echo "WOULD CONVERT: $file"
    rm -f -- "$current_tmp"
    current_tmp=
    converted=$((converted + 1))
    continue
  fi

  # --verify-index: не публікуємо результат, якщо він відрізняється від
  # очікуваного staged blob. Це захищає від невірного визначення кодування.
  if [ "$verify_index" -eq 1 ]; then
    index_tmp=$(mktemp "${file}.index.XXXXXX")
    if ! git show ":$file" > "$index_tmp"; then
      echo "MIGRATE-KOI8U-UTF8_FAIL: cannot read staged blob for $file" >&2
      exit 2
    fi
    if ! cmp -s "$current_tmp" "$index_tmp"; then
      echo "MIGRATE-KOI8U-UTF8_FAIL: converted output differs from staged blob: $file" >&2
      exit 1
    fi
    rm -f -- "$index_tmp"
    index_tmp=
    echo "MIGRATE-KOI8U-UTF8_INDEX_MATCH: $file"
  fi

  # Зберігаємо executable bit та інші права перед атомарною заміною.
  chmod --reference="$file" "$current_tmp"
  mv "$current_tmp" "$file"
  current_tmp=
  converted=$((converted + 1))
done < "$file_list"

echo "MIGRATE-KOI8U-UTF8: converted=$converted binary_skipped=$skipped_binary unknown_skipped=$skipped_unknown dry_run=$dry"
