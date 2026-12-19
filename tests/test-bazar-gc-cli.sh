#!/bin/sh

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bazar="$repo_root/tools/pascal/bazar"
test -x "$bazar"

# bazar п╢я─я┐п╨я┐я■ я─я√п╢п╫п╦п╪ KOI8-U (ADR 0046), п╟ я├п╣п╧ я└п╟п╧п╩ Б─■ UTF-8. п°п╣п╤п╟ я▐п╡п╫п╟:
# п╨п╬п╤п╣п╫ п╡п╦п╡я√п╢ п©п╣я─п╣п╨п╬п╢п╬п╡я┐я■я┌я▄я│я▐ п©п╣я─п╣п╢ п╥п╡я√я─п╨п╬я▌, я√п╫п╟п╨я┬п╣ п╤п╬п╢п╣п╫ я┬п╟п╠п╩п╬п╫ п╫п╣ п╥п╠я√пЁп╟я■я┌я▄я│я▐.
command -v iconv >/dev/null 2>&1 || { echo "п©п╬я┌я─я√п╠п╣п╫ iconv: п╪п╣п╤п╟ KOI8-U -> UTF-8" >&2; exit 1; }
utf8() { iconv -f KOI8-U -t UTF-8; }

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

store="$tmp_dir/store"
mkdir -p "$store/unreferenced-package"
printf 'must stay\n' > "$store/unreferenced-package/keep"

output=$("$bazar" gc --dry-run --root "$store" | utf8)
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq 'Автоматичний GC заблоковано'
printf '%s\n' "$output" | grep -Fq 'Жоден файл не зм╕нено'
test -f "$store/unreferenced-package/keep"

if "$bazar" gc --root "$store" >"$tmp_dir/missing-dry-run.log" 2>&1; then
  echo "FAIL: gc without --dry-run unexpectedly succeeded" >&2
  exit 1
fi
grep -Fq 'лише з --dry-run' "$tmp_dir/missing-dry-run.log"
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" "$bazar" gc --dry-run --root >"$tmp_dir/missing-root.log" 2>&1; then
  echo "FAIL: gc silently accepted --root without a value" >&2
  exit 1
fi
grep -Fq 'п╕сля --root нема╓ значення' "$tmp_dir/missing-root.log"
test -f "$store/unreferenced-package/keep"

if BAZAR_ROOT="$store" "$bazar" gc --dry-run --root "" >"$tmp_dir/empty-root.log" 2>&1; then
  echo "FAIL: gc silently accepted an empty --root value" >&2
  exit 1
fi
grep -Fq 'п╕сля --root нема╓ шляху' "$tmp_dir/empty-root.log"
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
grep -Fq 'не може бути символьним посиланням' "$tmp_dir/symlink.log"

# A trailing separator must not hide the symlink from the root-path guard.
if "$bazar" gc --dry-run --root "$tmp_dir/store-link/" >"$tmp_dir/symlink-trailing.log" 2>&1; then
  echo "FAIL: symlink store root with trailing slash unexpectedly succeeded" >&2
  exit 1
fi
grep -Fq 'не може бути символьним посиланням' "$tmp_dir/symlink-trailing.log"
test -f "$store/unreferenced-package/keep"

# BAZAR_ROOT is the default when --root is omitted.
env_store="$tmp_dir/environment-store"
mkdir -p "$env_store/keep-package"
printf 'environment root must stay\n' > "$env_store/keep-package/keep"

output=$(BAZAR_ROOT="$env_store" "$bazar" gc --dry-run | utf8)
printf '%s\n' "$output"
printf '%s\n' "$output" | grep -Fq "Кор╕нь: $env_store/"
test -f "$env_store/keep-package/keep"

# An explicit --root overrides BAZAR_ROOT.
output=$(BAZAR_ROOT="$env_store" "$bazar" gc --dry-run --root "$store")
printf '%s\n' "$output" | grep -Fq "Кор╕нь: $store/"
test -f "$store/unreferenced-package/keep"
test -f "$env_store/keep-package/keep"

echo "Bazar GC CLI: PASS (read-only, explicit dry-run, symlink roots rejected)"
