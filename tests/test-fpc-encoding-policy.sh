#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Mutation tests for the pinned FPC encoding policy.
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
checker="$root/scripts/check-fpc-encoding-policy.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
src="$tmp/source"

fail() {
  echo "FPC_ENCODING_POLICY_TEST_FAIL: $*" >&2
  exit 1
}

fixture() {
  rm -rf "$src"
  mkdir -p "$src/compiler" "$src/rtl/charmaps" "$src/rtl/inc" \
    "$src/rtl/namespaced/common" "$src/rtl/ucmaps" \
    "$src/rtl/objpas/sysutils" "$src/rtl/unix" "$src/rtl/java" \
    "$src/rtl/os2" "$src/utils/fpcmkcfg" "$src/utils/dotutils" \
    "$src/packages/rtl-console/src/unix" \
    "$src/packages/libogcfpc/src/wiikeyboard"
  printf '%s\n' '      cpkoi8_u,' > "$src/compiler/widestr.pas"
  cat > "$src/rtl/charmaps/cpall.pas" <<'EOF'
{$IFDEF FPC_DOTTEDUNITS}
  { cyrillic code pages }
  System.CodePages.CPkoi8_u,
  { greek code pages }
{$ELSE FPC_DOTTEDUNITS}
  { cyrillic code pages }
  cpkoi8_u,
  { greek code pages }
{$ENDIF FPC_DOTTEDUNITS}
EOF
  : > "$src/rtl/inc/Makefile.rtl"
  : > "$src/rtl/fpmake.pp"
  : > "$src/rtl/namespaces.lst"
  : > "$src/utils/fpcmkcfg/fpc.cft"
  : > "$src/utils/fpcmkcfg/fpccfg.inc"
  : > "$src/rtl/objpas/sysutils/syscodepages.inc"
  : > "$src/rtl/unix/unixcp.pp"
  : > "$src/rtl/java/jwin2javacharset.inc"
  : > "$src/packages/rtl-console/src/unix/video.pp"
  : > "$src/packages/libogcfpc/src/wiikeyboard/wsksymdef.inc"
  : > "$src/rtl/unix/cwstring.pp"
  cat > "$src/rtl/os2/sysucode.inc" <<'EOF'
MaxCPMapping = 69;
MaxNonEqualCPMapping = 31;
EOF
  : > "$src/utils/dotutils/known.txt"
}

expect_reject() {
  label=$1
  if sh "$checker" "$src" > "$tmp/check.out" 2>&1; then
    fail "checker accepted mutation: $label"
  fi
}

fixture
sh "$checker" "$src" > "$tmp/check.out" 2>&1 || fail "clean FPC fixture was rejected"

fixture
printf '%s\n' '  (cp:1251; name:legacy;)' >> "$src/rtl/objpas/sysutils/syscodepages.inc"
expect_reject "runtime numeric mapping"

fixture
printf '\153\157\151\070\055\162' >> "$src/compiler/widestr.pas"
expect_reject "compiler alias"

fixture
printf '%s\n' 'CP1251UNIT=cp1251.ppu' >> "$src/rtl/inc/Makefile.rtl"
expect_reject "RTL build variable"

fixture
printf '%s\n' "    T:=P.Targets.AddUnit('cp1251.pas');" >> "$src/rtl/fpmake.pp"
expect_reject "RTL package target"

fixture
printf '%s\n' 'charmaps/cp1251.pas=System.CodePages.CP1251.pas' >> "$src/rtl/namespaces.lst"
expect_reject "namespace registration"

fixture
printf '%s\n' '  (WinCP: 1251; OS2CP: 1251; UConvObj: nil),' >> "$src/rtl/os2/sysucode.inc"
expect_reject "OS/2 map"

fixture
printf '%s\n' '    if cp=866 then' >> "$src/rtl/unix/cwstring.pp"
expect_reject "AIX conversion fallback"

fixture
printf '%s\n' '-FM/usr/share/fpc/unicode/' >> "$src/utils/fpcmkcfg/fpc.cft"
expect_reject "external map loader"

fixture
: > "$src/rtl/charmaps/cp1251.pas"
expect_reject "removed map source reappears"

echo "FPC_ENCODING_POLICY_TEST_PASS"
