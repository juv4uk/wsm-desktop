#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
BAZAR="${BAZAR:-$repo_root/tools/pascal/bazar}"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/bazar-gc-cli.XXXXXX")"
trap 'rm -rf -- "$tmp"' EXIT

store="$tmp/store"
mkdir -p "$store/kept-package"
printf '%s\n' 'must survive GC preview' > "$store/kept-package/keep"
before="$(sha256sum "$store/kept-package/keep" | cut -d' ' -f1)"

output="$("$BAZAR" gc --root "$store")"
printf '%s\n' "$output"
grep -Fq 'Автоматичний GC заблоковано' <<< "$output"
grep -Fq 'Жоден пакет не позначено кандидатом' <<< "$output"
grep -Fq 'Жоден файл не змінено' <<< "$output"

after="$(sha256sum "$store/kept-package/keep" | cut -d' ' -f1)"
[[ -f "$store/kept-package/keep" && "$before" == "$after" ]]

# The CLI must apply the same no-symlink root boundary as install/remove.
ln -s "$store" "$tmp/store-link"
if "$BAZAR" gc --root "$tmp/store-link" >"$tmp/link.out" 2>"$tmp/link.err"; then
  printf '%s\n' 'FAIL: GC accepted a symlink store root' >&2
  exit 1
fi
grep -Fq 'символьним посиланням' "$tmp/link.err"
[[ -f "$store/kept-package/keep" ]]

printf '%s\n' 'Bazar GC CLI: PASS (preview only; store unchanged)'
