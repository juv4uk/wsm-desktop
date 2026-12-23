#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кладе зібраний образ Вишні у вмістилище пакетів: <корінь>/wsm-vyshnia-<версія>-<7 hex>.
# Назву з хешем і перевірку робить сам bazar, тут лише складання теки пакета.
#
#   bash kernel/package-bazar.sh [тека-збірки] [корінь-сховища]
#
# Типово: kernel/out і /bazar. Друкує шлях пакета останнім рядком.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/kernel/out}"
STORE="${2:-/bazar}"
CARD="$ROOT/kernel/package/package.card"

for file in "$OUT/wsm-k0-uefi.img" "$OUT/wsm-state-template.disk"; do
  [[ -s "$file" ]] || { echo "BAZAR-PACKAGE-FAIL: нема $file (спершу build-uefi-image.sh)" >&2; exit 1; }
done

make -C "$ROOT/tools/pascal" bazar >/dev/null
BAZAR="$ROOT/tools/pascal/bazar"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

name="$(sed -n 's/^id=//p' "$CARD" | tr -d '\r')-$(sed -n 's/^version=//p' "$CARD" | tr -d '\r')"
mkdir "$work/payload"
cp "$CARD" "$ROOT/kernel/package/icon.txt" "$work/payload/"
cp "$OUT/wsm-k0-uefi.img" "$OUT/wsm-state-template.disk" "$work/payload/"
chmod 0644 "$work/payload"/*
"$BAZAR" pack "$work/payload" "$work/$name.nar" >/dev/null
mkdir -p "$STORE"
STORE="$(cd "$STORE" && pwd)"
"$BAZAR" install "$work/$name.nar" --root "$STORE"
hash="$(sha256sum "$work/$name.nar" | cut -c1-7)"
[[ -s "$STORE/$name-$hash/wsm-k0-uefi.img" ]] || { echo "BAZAR-PACKAGE-FAIL: пакета $name-$hash нема в $STORE" >&2; exit 1; }
echo "$STORE/$name-$hash"
