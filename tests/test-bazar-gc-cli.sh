#!/bin/sh
# âÁÊÔÉ, Á ÎÅ ÌÏËÁÌØ: ÄÖÅÒÅÌÁ Ê ÄÏËÕÍÅÎÔÉ - KOI8-U, ¦ grep Õ UTF-8
# ÌÏËÁÌ¦ ××ÁÖÁ× ÂÉ §È Ä×¦ÊËÏ×ÉÍÉ (docs/encoding/KOI8U-MIGRATION-MAP.md).
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
bazar="$repo_root/tools/pascal/bazar"
test -x "$bazar"

command -v iconv >/dev/null 2>&1 || { echo "iconv is required for readable KOI8-U logs" >&2; exit 1; }
show_koi8u() { iconv -f KOI8-U -t UTF-8; }

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT HUP INT TERM

store="$tmp_dir/store"
mkdir -p "$store/unreferenced-package"
printf 'must stay\n' > "$store/unreferenced-package/keep"

output=$(env -u LC_ALL "$bazar" gc --dry-run --root "$store")
printf '%s\\n' "$output" | show_koi8u
printf '%s\n' "$output" | LC_ALL=C grep -Fq 'á×ÔÏÍÁÔÉÞÎÉÊ GC ÚÁÂÌÏËÏ×ÁÎÏ'
printf '%s\n' "$output" | LC_ALL=C grep -Fq 'öÏÄÅÎ ÆÁÊÌ ÎÅ ÚÍ¦ÎÅÎÏ'
test -f "$store/unreferenced-package/keep"

if env -u LC_ALL "$bazar" gc --root "$store" >"$tmp_dir/missing-dry-run.log" 2>&1; then
  echo "FAIL: gc without --dry-run unexpectedly succeeded" >&2
  exit 1
fi
LC_ALL=C grep -Fq 'ÌÉÛÅ Ú --dry-run' "$tmp_dir/missing-dry-run.log"
test -f "$store/unreferenced-package/keep"

if env -u LC_ALL BAZAR_ROOT="$store" "$bazar" gc --dry-run --root >"$tmp_dir/missing-root.log" 2>&1; then
  echo "FAIL: gc silently accepted --root without a value" >&2
  exit 1
fi
LC_ALL=C grep -Fq 'Ð¦ÓÌÑ --root ÎÅÍÁ¤ ÚÎÁÞÅÎÎÑ' "$tmp_dir/missing-root.log"
test -f "$store/unreferenced-package/keep"

if env -u LC_ALL BAZAR_ROOT="$store" "$bazar" gc --dry-run --root "" >"$tmp_dir/empty-root.log" 2>&1; then
  echo "FAIL: gc silently accepted an empty --root value" >&2
  exit 1
fi
LC_ALL=C grep -Fq 'Ð¦ÓÌÑ --root ÎÅÍÁ¤ ÛÌÑÈÕ' "$tmp_dir/empty-root.log"
test -f "$store/unreferenced-package/keep"

if env -u LC_ALL "$bazar" gc --dry-run --hash deadbee --root "$store" >"$tmp_dir/unexpected-option.log" 2>&1; then
  echo "FAIL: gc silently accepted install-only --hash" >&2
  exit 1
fi
test -f "$store/unreferenced-package/keep"

ln -s "$store" "$tmp_dir/store-link"
if env -u LC_ALL "$bazar" gc --dry-run --root "$tmp_dir/store-link" >"$tmp_dir/symlink.log" 2>&1; then
  echo "FAIL: symlink store root unexpectedly succeeded" >&2
  exit 1
fi
LC_ALL=C grep -Fq 'ÎÅ ÍÏÖÅ ÂÕÔÉ ÓÉÍ×ÏÌØÎÉÍ ÐÏÓÉÌÁÎÎÑÍ' "$tmp_dir/symlink.log"

# A trailing separator must not hide the symlink from the root-path guard.
if env -u LC_ALL "$bazar" gc --dry-run --root "$tmp_dir/store-link/" >"$tmp_dir/symlink-trailing.log" 2>&1; then
  echo "FAIL: symlink store root with trailing slash unexpectedly succeeded" >&2
  exit 1
fi
LC_ALL=C grep -Fq 'ÎÅ ÍÏÖÅ ÂÕÔÉ ÓÉÍ×ÏÌØÎÉÍ ÐÏÓÉÌÁÎÎÑÍ' "$tmp_dir/symlink-trailing.log"
test -f "$store/unreferenced-package/keep"

# BAZAR_ROOT is the default when --root is omitted.
env_store="$tmp_dir/environment-store"
mkdir -p "$env_store/keep-package"
printf 'environment root must stay\n' > "$env_store/keep-package/keep"

output=$(env -u LC_ALL BAZAR_ROOT="$env_store" "$bazar" gc --dry-run)
printf '%s\\n' "$output" | show_koi8u
printf '%s\n' "$output" | LC_ALL=C grep -Fq "ëÏÒ¦ÎØ: $env_store/"
test -f "$env_store/keep-package/keep"

# An explicit --root overrides BAZAR_ROOT.
output=$(env -u LC_ALL BAZAR_ROOT="$env_store" "$bazar" gc --dry-run --root "$store")
printf '%s\n' "$output" | LC_ALL=C grep -Fq "ëÏÒ¦ÎØ: $store/"
test -f "$store/unreferenced-package/keep"
test -f "$env_store/keep-package/keep"

echo "Bazar GC CLI: PASS (read-only, explicit dry-run, symlink roots rejected)"
