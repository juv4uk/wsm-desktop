#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Load the upstream FPC KOI8-U map into the compiler (compile-time source decoding).
# The runtime RTL mapping remains supplied by cpkoi8_u; this script only prepares
# the compiler's documented -FM binary-map search directory.
set -euo pipefail

fail() {
  echo "FPC-KOI8U-MAP-FAIL: $*" >&2
  exit 1
}

[[ $# -eq 2 ]] || fail "usage: $0 FPC_BINARY OUTPUT_DIRECTORY"
compiler=$1
out=$2
[[ -x "$compiler" ]] || fail "compiler is not executable: $compiler"
command -v curl >/dev/null 2>&1 || fail "curl is required"
command -v git >/dev/null 2>&1 || fail "git is required"

# These are upstream Free Pascal release_3_2_2 sources, pinned by commit and
# Git blob object IDs. The table itself is not authored or modified by WSM.
upstream="0d122c49534b480be9284c21bd60b53d99904346"
raw="https://raw.githubusercontent.com/fpc/FPCSource/$upstream"
map_blob="c533b394097d21385954701816ee16233506d3fc"
tool_blob="f487875a629a26a6d8c2087e96c6eff3c769300c"

mkdir -p "$out/source" "$out/bin" "$out/units" "$out/charset"
curl --fail --location --silent --show-error --retry 3 \
  "$raw/rtl/ucmaps/koi8-u.txt" -o "$out/source/koi8-u.txt"
curl --fail --location --silent --show-error --retry 3 \
  "$raw/utils/creumap.pp" -o "$out/source/creumap.pp"

actual=$(git hash-object "$out/source/koi8-u.txt")
[[ "$actual" == "$map_blob" ]] || fail "upstream KOI8-U map blob mismatch: $actual"
actual=$(git hash-object "$out/source/creumap.pp")
[[ "$actual" == "$tool_blob" ]] || fail "upstream creumap source blob mismatch: $actual"

# Build and use the official FPC creumap utility. It emits the .bcm files that
# the compiler loads through its documented -FM option.
"$compiler" -O2 -Mobjfpc -Sh \
  -FU"$out/units" -FE"$out/bin" -o"$out/bin/creumap" \
  "$out/source/creumap.pp"

cp "$out/source/koi8-u.txt" "$out/source/cp21866.txt"
(
  cd "$out/source"
  "$out/bin/creumap" koi8-u 21866
  "$out/bin/creumap" cp21866 21866
)

cp "$out/source/koi8-u_le.bcm" "$out/charset/"
cp "$out/source/koi8-u_be.bcm" "$out/charset/"
cp "$out/source/cp21866_le.bcm" "$out/charset/"
cp "$out/source/cp21866_be.bcm" "$out/charset/"
[[ -s "$out/charset/koi8-u_le.bcm" ]] || fail "missing KOI8-U compiler map"
[[ -s "$out/charset/cp21866_le.bcm" ]] || fail "missing CP21866 compiler map"

# Our pinned FPC package reads PPC_CONFIG_PATH/fpc.cfg. Make the mapping
# available to every later compiler invocation in that job, not just this test.
if [[ -n "${PPC_CONFIG_PATH:-}" ]]; then
  cfg="$PPC_CONFIG_PATH/fpc.cfg"
  [[ -f "$cfg" ]] || fail "PPC_CONFIG_PATH has no fpc.cfg: $cfg"
  if ! grep -Fqx -- "-FM$out" "$cfg"; then
    printf '\n-FM%s\n' "$out" >> "$cfg"
  fi
fi

echo "FPC-KOI8U-MAP-PASS: upstream map $map_blob; compiler search root $out"
