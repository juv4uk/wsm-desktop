#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Behavioral contract for the native FPC icon generator.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GENERATOR="${1:-$ROOT/ui/build/wsm-gen-icons}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

[[ -x "$GENERATOR" ]] || {
  echo "icon generator is not executable: $GENERATOR" >&2
  exit 1
}

"$GENERATOR" --selftest
"$GENERATOR" --check --ppm="$TMP/icons.ppm"

# PPM P6 header: 7 columns, 2 rows of 32x32 icons, with a one-pixel frame,
# rendered at 4x scale.
printf 'P6\n952 272\n255\n' > "$TMP/header.expected"
dd if="$TMP/icons.ppm" of="$TMP/header.actual" bs=1 count=15 status=none
cmp "$TMP/header.expected" "$TMP/header.actual"
expected_bytes=$((15 + 952 * 272 * 3))
actual_bytes="$(wc -c < "$TMP/icons.ppm")"
[[ "$actual_bytes" -eq "$expected_bytes" ]] || {
  echo "wrong PPM size: expected=$expected_bytes actual=$actual_bytes" >&2
  exit 1
}

# --check must reject stale input and must never rewrite it.
cp "$ROOT/ui/src/vy_icons_data.inc" "$TMP/stale.inc"
printf '\n{ stale fixture }\n' >> "$TMP/stale.inc"
cp "$TMP/stale.inc" "$TMP/stale.before"
if "$GENERATOR" --check --inc="$TMP/stale.inc" >"$TMP/stale.out" 2>&1; then
  echo "--check accepted a stale icon include" >&2
  exit 1
fi
cmp "$TMP/stale.before" "$TMP/stale.inc"

# A missing include is a failure too; no empty file is created.
if "$GENERATOR" --check --inc="$TMP/missing.inc" >"$TMP/missing.out" 2>&1; then
  echo "--check accepted a missing icon include" >&2
  exit 1
fi
[[ ! -e "$TMP/missing.inc" ]]

echo "WSM_GEN_ICONS_SHELL_SELFTEST_PASS"
