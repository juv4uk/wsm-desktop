#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Probe the exact pinned x86_64-embedded RTL used by kernel/build-uefi-image.sh.
# This checks upstream FPC units only; it never embeds or implements a charset table.
set -euo pipefail

fail() {
  echo "KOI8U-EMBEDDED-PROBE-FAIL: $*" >&2
  exit 1
}

[[ -n "${FPC_COMPILER:-}" && -x "${FPC_COMPILER:-}" ]] || fail "FPC_COMPILER must point to ppcrossx64"
[[ -n "${FPC_RTL:-}" && -d "${FPC_RTL:-}" ]] || fail "FPC_RTL must point to x86_64-embedded RTL"
[[ -n "${FPC_KOI8U_SOURCE:-}" && -f "${FPC_KOI8U_SOURCE:-}" ]] || fail "FPC_KOI8U_SOURCE must point to the checksum-verified upstream cpkoi8_u.pas"
[[ $# -eq 1 ]] || fail "usage: $0 OUTPUT_DIRECTORY"

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
OUT=$(mkdir -p "$1" && cd "$1" && pwd -P)
RTL_PARENT=$(dirname "$FPC_RTL")

{
  echo "compiler=$("$FPC_COMPILER" -iVDW)"
  echo "rtl=$FPC_RTL"
  echo "rtl_parent=$RTL_PARENT"
} | tee "$OUT/toolchain.txt"

echo "== Upstream FPC unit files in the embedded package tree =="
for unit in cpkoi8_u charset fpwidestring unicodedata; do
  found=$(find "$RTL_PARENT" -type f -iname "$unit.ppu" -print -quit 2>/dev/null || true)
  if [[ -n "$found" ]]; then
    printf '%s=FOUND:%s\n' "$unit" "$found"
  else
    printf '%s=NOT_FOUND\n' "$unit"
  fi
done | tee "$OUT/unit-files.txt"

compile_probe() {
  local name="$1"
  local source="$2"
  local dir="$OUT/$name"
  local log="$OUT/$name.log"
  mkdir -p "$dir"

  if "$FPC_COMPILER" -Tembedded -Px86_64 -n -Sh -dWSM_KERNEL \
       -Fu"$FPC_RTL" -FU"$dir" -FE"$dir" -Cn -O2 \
       "$ROOT/$source" >"$log" 2>&1; then
    echo "$name=AVAILABLE"
    return 0
  fi

  if grep -Eiq "Can't find unit|cannot find unit|can't find unit" "$log"; then
    echo "$name=UNAVAILABLE"
    grep -Ei "Can't find unit|cannot find unit|can't find unit" "$log" | tail -4
    return 0
  fi

  cat "$log" >&2
  fail "$name failed for a reason other than an unavailable upstream unit"
}

{
  echo "== Compile probes with the exact K0 RTL search path =="
  compile_probe cpkoi8_u kernel/tests/koi8u_embedded_cpkoi8u_probe.lpr
  compile_probe charset kernel/tests/koi8u_embedded_charset_probe.lpr
  compile_probe fpwidestring kernel/tests/koi8u_embedded_fpwidestring_probe.lpr
  compile_probe combined kernel/tests/koi8u_embedded_combined_probe.lpr
  compile_probe charset_mapping kernel/tests/koi8u_embedded_charset_mapping_probe.lpr

  echo "== Compile the checksum-pinned official FPC 3.2.2 KOI8-U unit =="
  upstream_dir="$OUT/upstream-cpkoi8u"
  mkdir -p "$upstream_dir"
  if ! "$FPC_COMPILER" -Tembedded -Px86_64 -n -Sh -dWSM_KERNEL \
       -Fu"$FPC_RTL" -FU"$upstream_dir" -FE"$upstream_dir" -Cn -O2 \
       "$FPC_KOI8U_SOURCE" >"$OUT/upstream-cpkoi8u.log" 2>&1; then
    cat "$OUT/upstream-cpkoi8u.log" >&2
    fail "official upstream cpkoi8_u.pas does not compile against the pinned embedded RTL"
  fi
  test -s "$upstream_dir/cpkoi8_u.ppu" || fail "upstream cpkoi8_u.ppu was not produced"

  echo "== Compile charset API probe with the upstream PPU available =="
  dir="$OUT/charset-mapping-upstream"
  mkdir -p "$dir"
  if ! "$FPC_COMPILER" -Tembedded -Px86_64 -n -Sh -dWSM_KERNEL \
       -Fu"$upstream_dir" -Fu"$FPC_RTL" -FU"$dir" -FE"$dir" -Cn -O2 \
       "$ROOT/kernel/tests/koi8u_embedded_charset_mapping_probe.lpr" \
       >"$OUT/charset-mapping-upstream.log" 2>&1; then
    cat "$OUT/charset-mapping-upstream.log" >&2
    fail "charset/GetMap/GetUnicode probe did not compile with upstream cpkoi8_u"
  fi
  echo "official_fpc_3_2_2_source_to_embedded=COMPILED"
  echo "official_cpkoi8u_ppu=$upstream_dir/cpkoi8_u.ppu"
} | tee "$OUT/probe-results.txt"

echo "KOI8U_EMBEDDED_PROBE=PASS"
echo "report=$OUT/probe-results.txt"
