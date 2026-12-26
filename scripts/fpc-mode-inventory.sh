#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 AHAPXICT
# Перелік Pascal-джерел репозиторію й мовного режиму кожного файла (issue #3414).
# Друк у stdout: шлях<TAB>розширення<TAB>вид<TAB>режим<TAB>область
#   вид:    program | unit | include
#   режим:  objfpc | fpc | none (директиви {$mode ...} у файлі немає)
#   область: перші дві теки шляху (tools/pascal, ui/src, kernel/src, ...)
# Нічого не змінює й не потребує fpc: лише читає відстежувані git файли.
set -eu
LC_ALL=C
export LC_ALL

files=$(mktemp)
trap 'rm -f "$files"' EXIT HUP INT TERM
git ls-files -- '*.pas' '*.pp' '*.lpr' '*.dpr' '*.inc' > "$files"

while IFS= read -r f; do
  ext=${f##*.}
  kind=$(grep -m1 -iE '^[[:space:]]*(program|unit|library|package)[[:space:]]' "$f" 2>/dev/null \
    | sed -E 's/^[[:space:]]*([A-Za-z]+).*/\1/' | tr 'A-Z' 'a-z' || true)
  case "$kind" in
    program|library) kind=program ;;
    unit|package) kind=unit ;;
    *) kind=include ;;
  esac
  # Директива мусить починати рядок: так коментар із згадкою «{$mode ...}»
  # (ui/tests/fpc_mode_hw_provider_selftest.lpr) не стає хибним режимом.
  mode=$(grep -m1 -iE '^[[:space:]]*\{\$mode[[:space:]]+[a-z]+' "$f" 2>/dev/null \
    | tr 'A-Z' 'a-z' \
    | sed -E 's/^[[:space:]]*\{\$mode[[:space:]]+([a-z]+).*/\1/' || true)
  [ -n "$mode" ] || mode=none
  area=${f%%/*}
  case "$area" in
    tools|ui|kernel)
      rest=${f#*/}
      case "$rest" in
        */*) area="$area/${rest%%/*}" ;;
      esac
      ;;
  esac
  printf '%s\t%s\t%s\t%s\t%s\n' "$f" "$ext" "$kind" "$mode" "$area"
done < "$files"
