#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# CLI contract: --check is read-only, rejects stale/missing input, and --png writes.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

GENERATOR="${GENERATOR:-ui/build/wsm-gen-icons}"
CANONICAL="ui/src/vy_icons_data.inc"
TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/volnosti-icons-cli.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

if [[ ! -x "$GENERATOR" ]]; then
  echo "Icon generator is not executable: $GENERATOR" >&2
  exit 1
fi
if [[ ! -f "$CANONICAL" ]]; then
  echo "Canonical icon include is missing: $CANONICAL" >&2
  exit 1
fi

cp "$CANONICAL" "$TMP_DIR/matching.inc"
chmod 0444 "$TMP_DIR/matching.inc"
"$GENERATOR" --check --inc="$TMP_DIR/matching.inc"
if ! cmp -s "$CANONICAL" "$TMP_DIR/matching.inc"; then
  echo "--check modified the matching include" >&2
  exit 1
fi

printf 'stale sentinel\n' > "$TMP_DIR/stale.inc"
if "$GENERATOR" --check --inc="$TMP_DIR/stale.inc" >/dev/null 2>&1; then
  echo "--check accepted a stale include" >&2
  exit 1
fi
if [[ "$(cat "$TMP_DIR/stale.inc")" != "stale sentinel" ]]; then
  echo "--check modified a stale include" >&2
  exit 1
fi

if "$GENERATOR" --check --inc="$TMP_DIR/missing.inc" >/dev/null 2>&1; then
  echo "--check accepted a missing include" >&2
  exit 1
fi
if [[ -e "$TMP_DIR/missing.inc" ]]; then
  echo "--check created a missing include" >&2
  exit 1
fi

"$GENERATOR" --check --png "$TMP_DIR/icons-preview.png"
if [[ ! -s "$TMP_DIR/icons-preview.png" ]]; then
  echo "--png did not create a non-empty preview" >&2
  exit 1
fi

echo "OK: FPC icon generator CLI is read-only in --check mode and emits PNG preview"
