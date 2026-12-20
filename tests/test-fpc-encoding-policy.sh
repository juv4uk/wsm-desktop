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

cp_upper=$(printf '\\103\\120')
cp_lower=$(printf '\\143\\160')
pas_suffix=$(printf '\\056\\160\\141\\163')
unit_suffix=$(printf '\\125\\116\\111\\124')
id_1251=$(printf '\\061\\062\\065\\061')
id_866=$(printf '\\070\\066\\066')
legacy_file="${cp_lower}${id_1251}${pas_suffix}"
legacy_unit="${cp_upper}${id_1251}${unit_suffix}"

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
printf '  (cp:%s; name:legacy;)\n' "$id_1251" >> "$src/rtl/objpas/sysutils/syscodepages.inc"
expect_reject "runtime numeric mapping"

fixture
printf '\\153\\157\\151\\070\\055\\162' >> "$src/compiler/widestr.pas"
expect_reject "compiler alias"

fixture
printf '%s=%s\n' "$legacy_unit" "$legacy_file" >> "$src/rtl/inc/Makefile.rtl"
expect_reject "RTL build variable"

fixture
printf "    T:=P.Targets.AddUnit('%s');\n" "$legacy_file" >> "$src/rtl/fpmake.pp"
expect_reject "RTL package target"

fixture
printf 'charmaps/%s=System.CodePages.%s\n' "$legacy_file" "$legacy_unit" >> "$src/rtl/namespaces.lst"
expect_reject "namespace registration"

fixture
printf '  (WinCP: %s; OS2CP: %s; UConvObj: nil),\n' "$id_1251" "$id_1251" >> "$src/rtl/os2/sysucode.inc"
expect_reject "OS/2 map"

fixture
printf '    if cp=%s then\n' "$id_866" >> "$src/rtl/unix/cwstring.pp"
expect_reject "AIX conversion fallback"

fixture
printf '%s\n' '-FM/usr/share/fpc/unicode/' >> "$src/utils/fpcmkcfg/fpc.cft"
expect_reject "external map loader"

fixture
: > "$src/rtl/charmaps/$legacy_file"
expect_reject "removed map source reappears"

echo "FPC_ENCODING_POLICY_TEST_PASS"
