#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Реальний CLI-контракт FPC-генератора: код виходу, відмова від застарілого
# або відсутнього include, відсутність перезапису та PNG preview.
set -euo pipefail

GENERATOR="${1:?передайте шлях до wsm-gen-icons}"
if [[ ! -x "$GENERATOR" ]]; then
  printf 'ICON-CLI-FAIL: генератор не є виконуваним: %s\n' "$GENERATOR" >&2
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
INCLUDE="$TMP/vy_icons_data.inc"
MISSING="$TMP/missing.inc"
PREVIEW="$TMP/icons-preview.png"

"$GENERATOR" "--inc=$INCLUDE" >/dev/null
"$GENERATOR" --check "--inc=$INCLUDE" >/dev/null
cp "$INCLUDE" "$TMP/clean.inc"

printf '%s\n' '{ manual edit }' >> "$INCLUDE"
cp "$INCLUDE" "$TMP/stale.inc"
if "$GENERATOR" --check "--inc=$INCLUDE" >/dev/null 2>&1; then
  printf 'ICON-CLI-FAIL: --check прийняв застарілий include\n' >&2
  exit 1
fi
cmp "$TMP/stale.inc" "$INCLUDE"

if "$GENERATOR" --check "--inc=$MISSING" >/dev/null 2>&1; then
  printf 'ICON-CLI-FAIL: --check прийняв відсутній include\n' >&2
  exit 1
fi
if [[ -e "$MISSING" ]]; then
  printf 'ICON-CLI-FAIL: --check створив відсутній include\n' >&2
  exit 1
fi

cp "$TMP/clean.inc" "$INCLUDE"
"$GENERATOR" --check "--inc=$INCLUDE" --png "$PREVIEW" >/dev/null
if [[ ! -s "$PREVIEW" ]]; then
  printf 'ICON-CLI-FAIL: PNG preview порожній або не створений\n' >&2
  exit 1
fi

printf 'ICON-GENERATOR-CLI-PASS: check, stale/missing refusal, no overwrite, PNG\n'
