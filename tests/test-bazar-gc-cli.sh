#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bazar="$repo_root/tools/pascal/bazar"
test -x "$bazar"

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

store="$tmp_dir/store"
mkdir -p "$store/unreferenced-package"
printf 'must stay\n' > "$store/unreferenced-package/keep"

output=$(run_bazar gc --dry-run --root "$store")
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq 'Автоматичний GC заблоковано'
printf '%s\n' "$output" | grep -Fq 'Жоден файл не змінено'
test -f "$store/unreferenced-package/keep"
echo "PASS: gc without --dry-run is rejected without touching the package"
echo "PASS: explicit-root preview reports refusal and leaves package untouched"

if run_bazar gc --root "$store" >"$tmp_dir/missing-dry-run.log" 2>&1; then
  echo "FAIL: gc without --dry-run unexpectedly succeeded" >&2
  exit 1
fi
expect_log 'gc without --dry-run is refused' 'лише з --dry-run' "$tmp_dir/missing-dry-run.log"
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" run_bazar gc --dry-run --root >"$tmp_dir/missing-root.log" 2>&1; then
  echo "FAIL: gc silently accepted --root without a value" >&2
  exit 1
fi
expect_log 'missing --root value is refused' 'після --root немає значення' "$tmp_dir/missing-root.log"
echo "PASS: missing --root value is rejected"
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" run_bazar gc --dry-run --root "" >"$tmp_dir/empty-root.log" 2>&1; then
  echo "FAIL: gc silently accepted an empty --root value" >&2
  exit 1
fi
expect_log 'empty --root value is refused' 'після --root немає шляху' "$tmp_dir/empty-root.log"
echo "PASS: empty --root value is rejected"
test -f "$store/unreferenced-package/keep"

if run_bazar gc --dry-run --hash deadbee --root "$store" >"$tmp_dir/unexpected-option.log" 2>&1; then
  echo "FAIL: gc silently accepted install-only --hash" >&2
  exit 1
fi
echo "PASS: install-only option is rejected for gc"
test -f "$store/unreferenced-package/keep"

ln -s "$store" "$tmp_dir/store-link"
if run_bazar gc --dry-run --root "$tmp_dir/store-link" >"$tmp_dir/symlink.log" 2>&1; then
  echo "FAIL: symlink store root unexpectedly succeeded" >&2
  exit 1
fi
expect_log 'symlink root is refused' 'не може бути символьним посиланням' "$tmp_dir/symlink.log"
echo "PASS: symlink root is rejected"

# A trailing separator must not hide the symlink from the root-path guard.
if run_bazar gc --dry-run --root "$tmp_dir/store-link/" >"$tmp_dir/symlink-trailing.log" 2>&1; then
  echo "FAIL: symlink store root with trailing slash unexpectedly succeeded" >&2
  exit 1
fi
expect_log 'symlink root with trailing slash is refused' 'не може бути символьним посиланням' "$tmp_dir/symlink-trailing.log"
echo "PASS: symlink root with trailing slash is rejected"
test -f "$store/unreferenced-package/keep"

# BAZAR_ROOT is the default when --root is omitted.
env_store="$tmp_dir/environment-store"
mkdir -p "$env_store/keep-package"
printf 'environment root must stay\n' > "$env_store/keep-package/keep"

output=$(BAZAR_ROOT="$env_store" run_bazar gc --dry-run)
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq "Корінь: $env_store/"
test -f "$env_store/keep-package/keep"
echo "PASS: BAZAR_ROOT is used when --root is omitted"

# An explicit --root overrides BAZAR_ROOT.
output=$(BAZAR_ROOT="$env_store" run_bazar gc --dry-run --root "$store")
printf '%s\n' "$output" | grep -Fq "Корінь: $store/"
test -f "$store/unreferenced-package/keep"
test -f "$env_store/keep-package/keep"
echo "PASS: explicit --root overrides BAZAR_ROOT and both stores remain untouched"

echo "Bazar GC CLI: PASS (read-only, explicit dry-run, symlink roots rejected)"
