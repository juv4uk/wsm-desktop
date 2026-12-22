#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Guard for the Guix -> Vyshnia parity matrix: states must come from the
# documented vocabulary, functional claims must carry proof, and every module
# named in the matrix must still exist in the tree.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"
DOC=${PARITY_DOC:-docs/NATIVE-KERNEL-PARITY.md}

TMP=$(mktemp -d /tmp/wsm-parity-matrix.XXXXXX)
trap 'rm -rf "$TMP"' 0 HUP INT TERM

[ -s "$DOC" ] || { echo "PARITY_MATRIX_FAIL: $DOC відсутній" >&2; exit 1; }

# 1. Documented state vocabulary.
awk '/^## Як читати стани/{f=1;next} f&&/^## /{exit} f' "$DOC" |
  awk -F'|' '/^\|/ {gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2}' |
  grep -vE '^(Стан|---)$' |
  tr ',' '\n' |
  sed 's/^[ \t]*//; s/[ \t]*$//' |
  grep -E '^[A-Z]' > "$TMP/vocabulary"
[ -s "$TMP/vocabulary" ] || { echo "PARITY_MATRIX_FAIL: таблиця станів не читається" >&2; exit 1; }

# 2. Matrix rows: the capability table uses four columns.
awk '/^## Початкова матриця/{f=1;next} f&&/^## /{exit} f' "$DOC" |
  grep -E '^\|' | grep -vE '^\|[ -]+\|' > "$TMP/rows"
[ -s "$TMP/rows" ] || { echo "PARITY_MATRIX_FAIL: матриця не знайдена" >&2; exit 1; }

fail=0
while IFS= read -r row; do
  state=$(printf '%s' "$row" | awk -F'|' '{print $5}')
  code=$(printf '%s' "$row" | awk -F'|' '{print $3}')
  proof=$(printf '%s' "$row" | awk -F'|' '{print $4}')
  capability=$(printf '%s' "$row" | awk -F'|' '{print $2}' | sed 's/^[ \t]*//; s/[ \t]*$//')
  case "$capability" in
    'Можливість'|'---'|'') continue ;;
  esac

  # 2a. State tokens must belong to the vocabulary.
  printf '%s\n' "$state" |
    grep -oE '(QEMU|H170)-[A-Z]+|[A-Z][A-Z_]{2,}' |
    while IFS= read -r token; do
      case "$token" in
        QEMU-*|H170-*) ;;
        *FUNCTIONAL|*BOOTED|*OBSERVED|*IMPLEMENTED|*TESTED|*UNKNOWN|*DESIGNED|*COMPILED|*EVIDENCE) ;;
        *) continue ;;
      esac
      if ! grep -qxF "$token" "$TMP/vocabulary"; then
        printf '%s\n' "PARITY_MATRIX_FAIL: «$capability» вживає стан $token, якого немає в таблиці станів" >&2
        exit 1
      fi
    done || exit 1

  # 2b. A functional claim must name proof in the same row.
  case "$state" in
    *FUNCTIONAL*)
      haystack="$proof"
      case "$state" in
        *'#'[0-9]*) haystack="$haystack #ref" ;;
      esac
      case "$haystack" in
        *'#'[0-9]*|*'#'ref*|*PASS*|*marker*|*маркер*|*acceptance*|*WSM-*) ;;
        *) printf '%s\n' "PARITY_MATRIX_FAIL: «$capability» заявляє $state без доказу (немає посилання, PASS, маркера або acceptance)" >&2; fail=1 ;;
      esac
      ;;
  esac

  # 2c. Named modules must exist.
  printf '%s\n' "$code" | tr ',' '\n' | tr -d '`' | tr -s ' ' '\n' | while IFS= read -r ref; do
    ref=$(printf '%s' "$ref" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/\.$//')
    # Only lowercase paths and Pascal module names are treated as references;
    # prose such as "enumeration/SetMode." is not.
    case "$ref" in
      *[!a-z0-9_./-]*) continue ;;
    esac
    case "$ref" in
      *.pas|*/*|wsm.*|vy_*) ;;
      *) continue ;;
    esac
    found=
    for candidate in "$ref" "$ref.pas" "kernel/src/$ref" "kernel/src/$ref.pas" \
                     "ui/src/$ref" "ui/src/$ref.pas" "tools/pascal/$ref" \
                     "tools/pascal/$ref.pas" "kernel/$ref" "kernel/$ref.pas"; do
      if [ -e "$candidate" ]; then
        found=yes
        break
      fi
    done
    [ -n "$found" ] && continue
    printf '%s\n' "PARITY_MATRIX_FAIL: «$capability» посилається на $ref, якого немає в дереві" >&2
    exit 1
  done || exit 1
done < "$TMP/rows"

[ "$fail" -eq 0 ] || exit 1

echo "PARITY_MATRIX_PASS: стани з таблиці, функціональні заяви з доказом, усі названі модулі існують"
