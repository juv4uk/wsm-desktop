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

trim() { sed 's/^[[:space:]]*//; s/[[:space:]]*$//'; }

# 1. Documented state vocabulary.
sed -n '/^## Як читати стани/,/^## /p' "$DOC" |
  grep '^|' | cut -d'|' -f2 | trim | grep -vE '^(Стан|---)$' |
  tr ',' '\n' | trim | grep -E '^[A-Z]' > "$TMP/vocabulary"
[ -s "$TMP/vocabulary" ] || { echo "PARITY_MATRIX_FAIL: таблиця станів не читається" >&2; exit 1; }

# 2. Matrix rows.
sed -n '/^## Початкова матриця/,/^## /p' "$DOC" |
  grep -E '^\|' | grep -vE '^\|[ -]+\|' > "$TMP/rows"
[ -s "$TMP/rows" ] || { echo "PARITY_MATRIX_FAIL: матриця не знайдена" >&2; exit 1; }

fail=0
while IFS= read -r row; do
  capability=$(printf '%s' "$row" | cut -d'|' -f2 | trim)
  case "$capability" in
    'Можливість'|'---'|'') continue ;;
  esac
  code=$(printf '%s' "$row" | cut -d'|' -f3)
  proof=$(printf '%s' "$row" | cut -d'|' -f4)
  state=$(printf '%s' "$row" | cut -d'|' -f5)

  # 2a. Every state token must be documented.
  printf '%s\n' "$state" | tr -c -- '-A-Za-z0-9_\n' '\n' |
    grep -E '^(QEMU|H170)-|^[A-Z][A-Z_]{2,}$' > "$TMP/tokens" || :
  while IFS= read -r token; do
    [ -n "$token" ] || continue
    case "$token" in
      QEMU-*|H170-*) ;;
      *FUNCTIONAL|*BOOTED|*OBSERVED|*IMPLEMENTED|*TESTED|*UNKNOWN|*DESIGNED|*COMPILED|*EVIDENCE) ;;
      *) continue ;;
    esac
    if ! grep -qxF "$token" "$TMP/vocabulary"; then
      echo "PARITY_MATRIX_FAIL: «$capability» вживає стан $token, якого немає в таблиці станів" >&2
      fail=1
    fi
  done < "$TMP/tokens"

  # 2b. A functional claim must name its proof in the same row.
  case "$state" in
    *FUNCTIONAL*)
      haystack="$proof"
      case "$state" in
        *'#'[0-9]*) haystack="$haystack #ref" ;;
      esac
      case "$haystack" in
        *'#'[0-9]*|*'#'ref*|*PASS*|*marker*|*маркер*|*acceptance*|*WSM-*) ;;
        *)
          echo "PARITY_MATRIX_FAIL: «$capability» заявляє $state без доказу (немає посилання, PASS, маркера або acceptance)" >&2
          fail=1
          ;;
      esac
      ;;
  esac

  # 2c. Every named module must exist.
  printf '%s\n' "$code" | tr ',' '\n' | tr -d '`' | tr -s ' ' '\n' > "$TMP/refs"
  while IFS= read -r ref; do
    ref=$(printf '%s' "$ref" | trim | sed 's/\.$//')
    [ -n "$ref" ] || continue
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
    [ -n "$found" ] || {
      echo "PARITY_MATRIX_FAIL: «$capability» посилається на $ref, якого немає в дереві" >&2
      fail=1
    }
  done < "$TMP/refs"
done < "$TMP/rows"

[ "$fail" -eq 0 ] || exit 1

echo "PARITY_MATRIX_PASS: стани з таблиці, функціональні заяви з доказом, усі названі модулі існують"
