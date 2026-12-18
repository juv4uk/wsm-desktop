#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Prepare the official FPC source-codepage mapping for KOI8-U / CP21866.
# FPC -Fm (lowercase m) loads <codepage-id>.txt; -FM is a different binary-map path.
set -euo pipefail

fail() { echo "FPC-KOI8U-SOURCE-MAP-FAIL: $*" >&2; exit 1; }
[[ $# -eq 2 ]] || fail "usage: $0 FPC_BINARY OUTPUT_DIRECTORY"
compiler=$1
out=$2
[[ -x "$compiler" ]] || fail "compiler is not executable: $compiler"
command -v curl >/dev/null 2>&1 || fail "curl is required"
command -v git >/dev/null 2>&1 || fail "git is required"

# Official Free Pascal release_3_2_2 text map, pinned by commit and Git blob ID.
upstream="0d122c49534b480be9284c21bd60b53d99904346"
raw="https://raw.githubusercontent.com/fpc/FPCSource/$upstream"
map_blob="c533b394097d21385954701816ee16233506d3fc"

mkdir -p "$out/bin" "$out/source"
curl --fail --location --silent --show-error --retry 3 \
  "$raw/rtl/ucmaps/koi8-u.txt" -o "$out/source/koi8-u.txt"
actual=$(git hash-object "$out/source/koi8-u.txt")
[[ "$actual" == "$map_blob" ]] || fail "upstream map blob mismatch: $actual"
cp "$out/source/koi8-u.txt" "$out/21866.txt"

# A source directive {$codepage 21866} resolves the numeric CP name loaded by -Fm21866.
cat > "$out/bin/fpc" <<'WRAPPER'
#!/usr/bin/env bash
set -euo pipefail
real_compiler="${FPC_KOI8U_REAL_COMPILER:?FPC_KOI8U_REAL_COMPILER is required}"
map_file="${FPC_KOI8U_MAP_FILE:?FPC_KOI8U_MAP_FILE is required}"
target="$PWD/21866.txt"
[[ -x "$real_compiler" ]] || { echo "KOI8-U FPC wrapper: real compiler missing" >&2; exit 127; }
[[ -s "$map_file" ]] || { echo "KOI8-U FPC wrapper: source map missing" >&2; exit 2; }
if [[ -e "$target" || -L "$target" ]]; then
  cmp -s "$target" "$map_file" || {
    echo "KOI8-U FPC wrapper: refusing to replace existing $target" >&2
    exit 2
  }
else
  ln -s "$map_file" "$target" 2>/dev/null || {
    [[ -e "$target" || -L "$target" ]] && cmp -s "$target" "$map_file" || exit 2
  }
fi
exec "$real_compiler" -Fm21866 -Fc21866 "$@"
WRAPPER
chmod +x "$out/bin/fpc"
echo "FPC-KOI8U-SOURCE-MAP-PASS: upstream blob $map_blob; compiler option -Fm21866"
