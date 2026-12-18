#!/bin/sh
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bazar="$repo_root/tools/pascal/bazar"
test -x "$bazar"

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

# Драйвер пише людський текст у KOI8-U (ADR 0043), а взірці в цьому файлі —
# UTF-8. Без перекодування на межі grep не знаходить жодного рядка, і крок
# падає, хоч повідомлення правильне.
u8() { iconv -f KOI8-U -t UTF-8; }
u8file() { iconv -f KOI8-U -t UTF-8 -- "$1"; }

store="$tmp_dir/store"
mkdir -p "$store/unreferenced-package"
printf 'must stay\n' > "$store/unreferenced-package/keep"

output=$("$bazar" gc --dry-run --root "$store" | u8)
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq 'Автоматичний GC заблоковано'
printf '%s\n' "$output" | grep -Fq 'Жоден файл не змінено'
test -f "$store/unreferenced-package/keep"

if "$bazar" gc --root "$store" >"$tmp_dir/missing-dry-run.log" 2>&1; then
  echo "FAIL: gc without --dry-run unexpectedly succeeded" >&2
  exit 1
fi
u8file "$tmp_dir/missing-dry-run.log" | grep -Fq 'лише з --dry-run'
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" "$bazar" gc --dry-run --root >"$tmp_dir/missing-root.log" 2>&1; then
  echo "FAIL: gc silently accepted --root without a value" >&2
  exit 1
fi
u8file "$tmp_dir/missing-root.log" | grep -Fq 'після --root немає значення'
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" "$bazar" gc --dry-run --root "" >"$tmp_dir/empty-root.log" 2>&1; then
  echo "FAIL: gc silently accepted an empty --root value" >&2
  exit 1
fi
u8file "$tmp_dir/empty-root.log" | grep -Fq 'після --root немає шляху'
test -f "$store/unreferenced-package/keep"

if "$bazar" gc --dry-run --hash deadbee --root "$store" >"$tmp_dir/unexpected-option.log" 2>&1; then
  echo "FAIL: gc silently accepted install-only --hash" >&2
  exit 1
fi
test -f "$store/unreferenced-package/keep"

ln -s "$store" "$tmp_dir/store-link"
if "$bazar" gc --dry-run --root "$tmp_dir/store-link" >"$tmp_dir/symlink.log" 2>&1; then
  echo "FAIL: symlink store root unexpectedly succeeded" >&2
  exit 1
fi
u8file "$tmp_dir/symlink.log" | grep -Fq 'не може бути символьним посиланням'

# A trailing separator must not hide the symlink from the root-path guard.
if "$bazar" gc --dry-run --root "$tmp_dir/store-link/" >"$tmp_dir/symlink-trailing.log" 2>&1; then
  echo "FAIL: symlink store root with trailing slash unexpectedly succeeded" >&2
  exit 1
fi
u8file "$tmp_dir/symlink-trailing.log" | grep -Fq 'не може бути символьним посиланням'
test -f "$store/unreferenced-package/keep"

# BAZAR_ROOT is the default when --root is omitted.
env_store="$tmp_dir/environment-store"
mkdir -p "$env_store/keep-package"
printf 'environment root must stay\n' > "$env_store/keep-package/keep"

output=$(BAZAR_ROOT="$env_store" "$bazar" gc --dry-run | u8)
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq "Корінь: $env_store/"
test -f "$env_store/keep-package/keep"

# An explicit --root overrides BAZAR_ROOT.
output=$(BAZAR_ROOT="$env_store" "$bazar" gc --dry-run --root "$store" | u8)
printf '%s\n' "$output" | grep -Fq "Корінь: $store/"
test -f "$store/unreferenced-package/keep"
test -f "$env_store/keep-package/keep"

echo "Bazar GC CLI: PASS (read-only, explicit dry-run, symlink roots rejected)"
