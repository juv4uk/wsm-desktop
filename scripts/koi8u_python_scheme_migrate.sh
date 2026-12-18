#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Add source-encoding declarations, then convert tracked Python and Guile
# sources through the repository's existing FPC cpkoi8_u-based converter.
set -euo pipefail

tool=\${1:-tools/pascal/koi8u-iconv}
if [[ ! -x "$tool" ]]; then
  printf 'KOI8U-SOURCE-FAIL: converter is not executable: %s\n' "$tool" >&2
  exit 2
fi

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT
report="$tmp_root/conversion.log"
: > "$report"

mapfile -d '' files < <(git ls-files -z -- '*.py' '*.scm')
converted=0
skipped=0

for path in "\${files[@]}"; do
  utf8="$tmp_root/source.utf8"
  koi8="$tmp_root/source.koi8u"

  case "$path" in
    *.py)
      if head -n 2 "$path" | grep -aFq 'coding: koi8-u'; then
        ((skipped += 1))
        continue
      fi
      if head -n 2 "$path" | grep -aEq 'coding[:=]'; then
        printf 'KOI8U-SOURCE-FAIL: unexpected existing Python encoding cookie: %s\n' "$path" >&2
        exit 2
      fi
      first=$(head -n 1 "$path")
      if [[ "$first" == '#!'* ]]; then
        {
          head -n 1 "$path"
          printf '# -*- coding: koi8-u -*-\n'
          tail -n +2 "$path"
        } > "$utf8"
      else
        {
          printf '# -*- coding: koi8-u -*-\n'
          cat "$path"
        } > "$utf8"
      fi
      ;;
    *.scm)
      if head -c 500 "$path" | grep -aFq 'coding: koi8-u'; then
        ((skipped += 1))
        continue
      fi
      {
        printf ';; coding: koi8-u\n'
        cat "$path"
      } > "$utf8"
      ;;
  esac

  printf 'FPC KOI8-U: %s\n' "$path"
  "$tool" --to-koi8u "$utf8" "$koi8" 2>> "$report"
  cat "$koi8" > "$path"
  ((converted += 1))
done

printf 'KOI8U-SOURCE-SUMMARY: converted=%s skipped=%s total=%s\n' \
  "$converted" "$skipped" "\${#files[@]}"
if [[ -s "$report" ]]; then
  printf '%s\n' 'KOI8U-SOURCE-PROJECTIONS:'
  cat "$report"
fi
