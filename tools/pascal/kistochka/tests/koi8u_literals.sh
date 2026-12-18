#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# К╕сточка й джерела в KOI8-U: директива кодування прийма╓ться, а байти
# рядкових л╕терал╕в потрапляють в образ досл╕вно, без перекодування.
# Аргументи: <к╕сточка>
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

kistochka=${1:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# ~Прив╕т~ у KOI8-U (RFC 2319): П=D0, р=D2, и=C9, в=D7, ╕=B3, т=D4.
lit='\320\322\311\327\263\324'
lit_bytes=$(printf '%b' "$lit")
# ~╜анок~ - л╕тери, яких нема╓ в KOI8-R: ╜=AD, а=C1, н=CE, о=CF, к=CB.
lit2='\255\301\316\317\313'
lit2_bytes=$(printf '%b' "$lit2")

check_variant() {
  variant=$1
  name=$(printf '%s' "$variant" | tr -cd 'A-Za-z0-9')
  src=$work/ku_$name.pas
  {
    printf 'program koi8u_%s;\n' "$name"
    printf '{$mode objfpc}{$H-}{$codepage %s}\n' "$variant"
    printf '{ Коментар у KOI8-U: \320\322\311\327\263\324 }\n'
    printf 'var S, T: PChar;\n'
    printf 'begin\n'
    printf "  S := '%b';\n" "$lit"
    printf "  T := '%b';\n" "$lit2"
    printf '  if S[0] <> #$D0 then Halt(1);\n'
    printf '  if T[0] <> #$AD then Halt(2);\n'
    printf '  Halt(0);\n'
    printf 'end.\n'
  } > "$src"

  if ! "$kistochka" -o "$work/ku_$name" "$src" >"$work/$name.log" 2>&1; then
    cat "$work/$name.log"
    echo "FAIL: К╕сточка не прийняла джерело з \$codepage $variant"
    exit 1
  fi
  if ! "$work/ku_$name" >/dev/null 2>&1; then
    echo "FAIL: програма з \$codepage $variant повернула ненульовий код"
    exit 1
  fi
  # Байти л╕терал╕в мають лежати в образ╕ досл╕вно, у тому ж порядку.
  if ! grep -qF -- "$lit_bytes" "$work/ku_$name"; then
    echo "FAIL: байти л╕терала не знайдено в образ╕ для \$codepage $variant"
    exit 1
  fi
  if ! grep -qF -- "$lit2_bytes" "$work/ku_$name"; then
    echo "FAIL: байти л╕терала з ╜ не знайдено в образ╕ для \$codepage $variant"
    exit 1
  fi
  echo "PASS: \$codepage $variant - байти л╕терал╕в у образ╕ досл╕вно"
}

check_variant koi8u
check_variant KOI8U
check_variant koi8-u
check_variant cp21866

# Негативний контроль: з╕псований байт у л╕терал╕ не ма╓ зб╕гатися з еталоном.
src=$work/bad.pas
printf 'program koi8u_bad;\n{$mode objfpc}{$H-}{$codepage koi8u}\nvar S: PChar;\nbegin\n  S := '"'"'%b'"'"';\n  Halt(0);\nend.\n' '\320\322\311\327\263\325' > "$src"
"$kistochka" -o "$work/bad" "$src" >/dev/null 2>&1 || { echo "FAIL: негативний контроль не з╕брався"; exit 1; }
if grep -qF -- "$lit_bytes" "$work/bad"; then
  echo "FAIL: перев╕рка байт╕в не розр╕зня╓ з╕псований л╕терал"
  exit 1
fi
echo "PASS: перев╕рка байт╕в розр╕зня╓ з╕псований л╕терал"

echo "KOI8U-LITERALS-PASS"
