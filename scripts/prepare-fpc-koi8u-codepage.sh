#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Prepare the official FPC source-codepage mapping for KOI8-U / CP21866.
# FPC -Fm (lowercase m) loads <codepage-id>.txt; -FM is only the binary-map path.
# The upstream map is identical in our supported FPC 3.2.2 and 3.3.1 sources,
# but both source commits and the map digest are pinned explicitly.
set -euo pipefail

fail() { echo "FPC-KOI8U-SOURCE-MAP-FAIL: $*" >&2; exit 1; }
[[ $# -eq 2 ]] || fail "usage: $0 FPC_BINARY OUTPUT_DIRECTORY"
compiler=$1
out=$2
[[ -x "$compiler" ]] || fail "compiler is not executable: $compiler"
command -v curl >/dev/null 2>&1 || fail "curl is required"
command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is required"
command -v git >/dev/null 2>&1 || fail "git is required"

version=$("$compiler" -iV)
case "$version" in
  3.2.2)
    upstream="0d122c49534b480be9284c21bd60b53d99904346"
    ;;
  3.3.1)
    upstream="9f09d0a4273d3a5430196b8404a32978938af0c1"
    ;;
  *)
    fail "unsupported FPC version $version (expected 3.2.2 or 3.3.1)"
    ;;
esac

# The exact upstream source is the one shipped by FPC; KOI8-U remains RFC 2319.
expected_sha256="854bad6ab67c3644c7b60758cff3d0f30eb54dc45a354c3e5ce470da4015f042"
expected_git_blob="c533b394097d21385954701816ee16233506d3fc"
raw="https://raw.githubusercontent.com/fpc/FPCSource/$upstream/rtl/ucmaps/koi8-u.txt"

mkdir -p "$out/bin" "$out/source"
curl --fail --location --silent --show-error --retry 3 \
  "$raw" -o "$out/source/koi8-u.txt"
printf '%s  %s\n' "$expected_sha256" "$out/source/koi8-u.txt" | sha256sum --check
actual_blob=$(git hash-object "$out/source/koi8-u.txt")
[[ "$actual_blob" == "$expected_git_blob" ]] || fail "upstream Git blob mismatch: $actual_blob"

# FPC's -Fm21866 resolves the text map as 21866.txt in the current directory.
# Keep one byte-identical, version-pinned map file for both supported compilers.
cp "$out/source/koi8-u.txt" "$out/21866.txt"

# The wrapper exposes this map from any Makefile working directory without
# modifying tracked files or replacing a pre-existing user file.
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

printf 'FPC-KOI8U-SOURCE-MAP-PASS: FPC %s commit %s; upstream SHA-256 %s; -Fm21866 (explicit source directive: {$codepage 21866})\n' "$version" "$upstream" "$expected_sha256"
