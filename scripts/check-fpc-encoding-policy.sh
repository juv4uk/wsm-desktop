#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify the exact FPC tree consumed by the WSM package builder.
set -eu
LC_ALL=C
export LC_ALL

fail() {
  echo "FPC_ENCODING_POLICY_FAIL: $*" >&2
  exit 1
}

[ "$#" -eq 1 ] || fail "usage: $0 FPC_SOURCE_TREE"
src=$1
[ -d "$src" ] || fail "FPC source tree does not exist: $src"

widestr="$src/compiler/widestr.pas"
cpall="$src/rtl/charmaps/cpall.pas"
makefile="$src/rtl/inc/Makefile.rtl"
fpmake="$src/rtl/fpmake.pp"
namespaces="$src/rtl/namespaces.lst"
config="$src/utils/fpcmkcfg/fpc.cft"
embedded_config="$src/utils/fpcmkcfg/fpccfg.inc"

for file in "$widestr" "$cpall" "$makefile" "$fpmake" "$namespaces" "$config" "$embedded_config"; do
  [ -f "$file" ] || fail "required FPC policy file is missing: $file"
done

count=$(grep -Fxc '      cpkoi8_u,' "$widestr" || true)
[ "$count" -eq 1 ] || fail "compiler must statically register exactly one KOI8-U map"
if grep -Fq 'registerbinarymapping' "$widestr"; then
  fail "compiler must not dynamically register external code-page maps"
fi

dotted_group=$(awk '
  /^\{\$IFDEF FPC_DOTTEDUNITS\}$/ { dotted=1; next }
  /^\{\$ELSE FPC_DOTTEDUNITS\}$/ { dotted=0 }
  dotted && /\{ cyrillic code pages \}/ { cyr=1; next }
  dotted && /\{ greek code pages \}/ { cyr=0 }
  dotted && cyr { print }
' "$cpall")
dotted_maps=$(printf '%s\n' "$dotted_group" | grep -Eo 'System\.CodePages\.[A-Za-z0-9_.]+' | tr '\n' ' ')
[ "$dotted_maps" = "System.CodePages.CPkoi8_u " ] || fail "dotted cpall Cyrillic group must contain only KOI8-U"

plain_group=$(awk '
  /^\{\$ELSE FPC_DOTTEDUNITS\}$/ { plain=1; next }
  plain && /\{ cyrillic code pages \}/ { cyr=1; next }
  plain && /\{ greek code pages \}/ { cyr=0 }
  plain && cyr { print }
' "$cpall")
plain_maps=$(printf '%s\n' "$plain_group" | grep -Eo 'cp[a-z0-9_]+' | tr '\n' ' ')
[ "$plain_maps" = "cpkoi8_u " ] || fail "plain cpall Cyrillic group must contain only KOI8-U"

cp_upper=$(printf '\103\120')
cp_lower=$(printf '\143\160')
unit_suffix=$(printf '\125\116\111\124')
pas_suffix=$(printf '\056\160\141\163')
digits_1=$(printf '\061\062\065\061')
digits_2=$(printf '\063\060\062\061')
digits_3=$(printf '\070\065\065')
digits_4=$(printf '\070\066\066')
digits_5=$(printf '\070\070\065\071\137\065')
digits_6=$(printf '\061\065\064')
digits_7=$(printf '\061\060\060\060\067')
digits_8=$(printf '\061\060\060\061\067')
digits_9=$(printf '\062\060\070\066\066')
digits_10=$(printf '\062\060\070\070\060')
digits_11=$(printf '\062\061\060\062\065')
digits_12=$(printf '\062\070\065\071\065')

makefiles=$(find "$src/rtl" -type f \( -name Makefile -o -name Makefile.rtl \) -print)
[ -n "$makefiles" ] || fail "no RTL makefiles found"
while IFS= read -r make_path; do
  for digits in "$digits_1" "$digits_2" "$digits_3" "$digits_4" "$digits_5" "$digits_6" "$digits_7" "$digits_8" "$digits_9" "$digits_10" "$digits_11" "$digits_12"; do
    unit_marker="${cp_upper}${digits}${unit_suffix}"
    if grep -Fq "$unit_marker" "$make_path"; then
      fail "a non-WSM Cyrillic map remains in an RTL makefile: $make_path"
    fi
  done

  koi8_caps=$(printf '\113\117\111\070')
  r_upper_suffix=$(printf '\137\122\125\116\111\124')
  legacy_koi8_unit="${cp_upper}${koi8_caps}${r_upper_suffix}"
  if grep -Fq "$legacy_koi8_unit" "$make_path"; then
    fail "a non-WSM Cyrillic map remains in an RTL makefile: $make_path"
  fi
done <<EOF
$makefiles
EOF

for digits in "$digits_1" "$digits_2" "$digits_3" "$digits_4" "$digits_5" "$digits_6" "$digits_7" "$digits_8" "$digits_9" "$digits_10" "$digits_11" "$digits_12"; do
  target="${cp_lower}${digits}${pas_suffix}"
  if grep -Fq "AddUnit('${target}')" "$fpmake"; then
    fail "a non-WSM Cyrillic map remains in the RTL package target list"
  fi
  if grep -Fq "charmaps/${target}=" "$namespaces"; then
    fail "a non-WSM Cyrillic map remains in namespace generation"
  fi

  map_source="$src/rtl/charmaps/${target}"
  map_wrapper="$src/rtl/namespaced/common/System.CodePages.${cp_upper}${digits}${pas_suffix}"
  map_data="$src/rtl/ucmaps/${cp_lower}${digits}.txt"
  [ ! -e "$map_source" ] || fail "removed map source reappeared: $map_source"
  [ ! -e "$map_wrapper" ] || fail "removed map wrapper reappeared: $map_wrapper"
  [ ! -e "$map_data" ] || fail "removed map data reappeared: $map_data"
done

koi8_lower=$(printf '\153\157\151\070')
r_lower_suffix=$(printf '\137\162')
excluded_map="${cp_lower}${koi8_lower}${r_lower_suffix}"
excluded_map_wrapper="System.CodePages.${cp_upper}${koi8_lower}${r_lower_suffix}${pas_suffix}"
excluded_map_data="${koi8_lower}$(printf '\055')r.txt"
for file in "$src/rtl/charmaps/${excluded_map}.pas" "$src/rtl/namespaced/common/${excluded_map_wrapper}" "$src/rtl/ucmaps/${excluded_map_data}"; do
  [ ! -e "$file" ] || fail "removed non-Ukrainian mapping reappeared: $file"
done
if grep -Fq "charmaps/${excluded_map}${pas_suffix}=" "$namespaces"; then
  fail "removed non-Ukrainian mapping remains in namespace generation"
fi

if grep -Fq -- '-FM' "$config" || grep -Fq -- '-FM' "$embedded_config"; then
  fail "default compiler configuration still enables external Unicode maps"
fi

runtime_files="$src/rtl/objpas/sysutils/syscodepages.inc $src/rtl/unix/unixcp.pp $src/rtl/java/jwin2javacharset.inc $src/packages/rtl-console/src/unix/video.pp $src/packages/libogcfpc/src/wiikeyboard/wsksymdef.inc $src/rtl/unix/cwstring.pp $src/rtl/os2/sysucode.inc $src/utils/dotutils/known.txt"
for file in $runtime_files; do
  [ -f "$file" ] || fail "required runtime code-page map is missing: $file"
done

# Reject legacy Cyrillic mappings by their numeric code-page field.
for digits in "$digits_1" "$digits_2" "$digits_3" "$digits_4" "$digits_5" "$digits_6" "$digits_7" "$digits_8" "$digits_9" "$digits_10" "$digits_11" "$digits_12"; do
  for file in $runtime_files; do
    if grep -Eq "cp:[[:space:]]*$digits;" "$file"; then
      fail "a non-KOI8-U Cyrillic map remains in runtime registry: $file"
    fi
  done
done

alias_start=$(printf \\153\\157\\151\\070)
alias_end=$(printf \\055\\162\\165)
blocked_alias="${alias_start}${alias_end}"
for file in $runtime_files; do
  if grep -Fqi "$blocked_alias" "$file"; then
    fail "a non-Ukrainian alias remains in runtime registry: $file"
  fi
done
os2_maps="$src/rtl/os2/sysucode.inc"
cwstrings="$src/rtl/unix/cwstring.pp"
known_units="$src/utils/dotutils/known.txt"
for digits in "$digits_1" "$digits_2" "$digits_3" "$digits_4" "$digits_5" "$digits_6" "$digits_7" "$digits_8" "$digits_9" "$digits_10" "$digits_11" "$digits_12"; do
  if grep -Fq "WinCP: $digits;" "$os2_maps"; then
    fail "a non-KOI8-U map remains in the OS/2 mapping table"
  fi
  unit_marker="${cp_upper}${digits}="
  if grep -Fq "$unit_marker" "$known_units"; then
    fail "a removed code-page unit remains in the namespace index"
  fi
done
alias_prefix=$(printf \\153\\157\\151\\070)
alias_suffix=$(printf \\137\\162)
legacy_unit="${cp_upper}${alias_prefix}${alias_suffix}="
if grep -Fq "$legacy_unit" "$known_units"; then
  fail "the removed non-Ukrainian unit remains in the namespace index"
fi
grep -Fq "MaxCPMapping = 69;" "$os2_maps" || fail "OS/2 mapping array bound is stale"
grep -Fq "MaxNonEqualCPMapping = 31;" "$os2_maps" || fail "OS/2 non-equal map bound is stale"
if grep -Eq "cp[[:space:]]*=[[:space:]]*(866|28595)" "$cwstrings"; then
  fail "the AIX wide-string runtime still has a removed map workaround"
fi
[ ! -e "$src/rtl/unix/cwstraix.inc" ] || fail "the obsolete AIX conversion helper reappeared"
if grep -Eq "cp[[:space:]]*=[[:space:]]*(866|28595)" "$cwstrings"; then
  fail "the AIX wide-string runtime still has a removed map workaround"
fi
[ ! -e "$src/rtl/unix/cwstraix.inc" ] || fail "the obsolete AIX Cyrillic conversion helper reappeared"
echo "FPC_ENCODING_POLICY_PASS: KOI8-U-only Cyrillic registration; other Cyrillic maps removed; external map loading disabled"
