#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кісточка й джерела в KOI8-U: директива кодування приймається, а байти
# рядкових літералів потрапляють в образ дослівно, без перекодування.
# Аргументи: <кісточка>
set -eu

kistochka=${1:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# "Привіт" у KOI8-U (RFC 2319): П=F0, р=D2, и=C9, в=D7, і=A6, т=D4.
lit='\360\322\311\327\246\324'
lit_bytes=$(printf '%b' "$lit")
# "ґанок" у KOI8-U: ґ=AD, а=C1, н=CE, о=CF, к=CB.
lit2='\255\301\316\317\313'
lit2_bytes=$(printf '%b' "$lit2")

check_variant() {
  variant=$1
  name=$(printf '%s' "$variant" | tr -cd 'A-Za-z0-9')
  src=$work/ku_$name.pas
  {
    printf 'program koi8u_%s;\n' "$name"
    printf '{$mode fpc}{$H-}{$codepage %s}\n' "$variant"
    printf '{ KOI8-U source literal test }\n'
    printf 'var S, T: PChar;\n'
    printf 'begin\n'
    printf "  S := '%b';\n" "$lit"
    printf "  T := '%b';\n" "$lit2"
    printf '  if S[0] <> #$F0 then Halt(1);\n'
    printf '  if T[0] <> #$AD then Halt(2);\n'
    printf '  Halt(0);\n'
    printf 'end.\n'
  } > "$src"

  if ! "$kistochka" -o "$work/ku_$name" "$src" >"$work/$name.log" 2>&1; then
    cat "$work/$name.log"
    echo "FAIL: Кісточка не прийняла джерело з \$codepage $variant"
    exit 1
  fi
  if ! "$work/ku_$name" >/dev/null 2>&1; then
    echo "FAIL: програма з \$codepage $variant повернула ненульовий код"
    exit 1
  fi
  # Байти літералів мають лежати в образі дослівно, у тому ж порядку.
  if ! grep -qF -- "$lit_bytes" "$work/ku_$name"; then
    echo "FAIL: байти літерала не знайдено в образі для \$codepage $variant"
    exit 1
  fi
  if ! grep -qF -- "$lit2_bytes" "$work/ku_$name"; then
    echo "FAIL: байти літерала з ґ не знайдено в образі для \$codepage $variant"
    exit 1
  fi
  echo "PASS: \$codepage $variant - байти літералів у образі дослівно"
}

check_variant KOI8-U
check_variant 21866

# Негативний контроль: зіпсований байт у літералі не має збігатися з еталоном.
src=$work/bad.pas
printf 'program koi8u_bad;\n{$mode fpc}{$H-}{$codepage KOI8-U}\nvar S: PChar;\nbegin\n  S := '"'"'%b'"'"';\n  Halt(0);\nend.\n' '\360\322\311\327\246\325' > "$src"
"$kistochka" -o "$work/bad" "$src" >/dev/null 2>&1 || { echo "FAIL: негативний контроль не зібрався"; exit 1; }
if grep -qF -- "$lit_bytes" "$work/bad"; then
  echo "FAIL: перевірка байтів не розрізняє зіпсований літерал"
  exit 1
fi
echo "PASS: перевірка байтів розрізняє зіпсований літерал"

# Ім'я змінної у KOI8-U: "від" = D7 B3 E4. Лексер має взяти цілі байти
# одним токеном, а не розсипати їх на частини.
src=$work/ku_ident.pas
{
  printf 'program koi8u_ident;\n'
  printf '{$mode fpc}{$H-}{$codepage KOI8-U}\n'
  printf 'var \327\263\344: LongInt;\n'
  printf 'begin\n'
  printf '  \327\263\344 := 5;\n'
  printf '  if \327\263\344 <> 5 then Halt(1);\n'
  printf '  Halt(0);\n'
  printf 'end.\n'
} > "$src"
if ! "$kistochka" -o "$work/ku_ident" "$src" >"$work/ident.log" 2>&1; then
  cat "$work/ident.log"
  echo "FAIL: ім'я з літер KOI8-U не розібралось"
  exit 1
fi
if ! "$work/ku_ident" >/dev/null 2>&1; then
  echo "FAIL: програма з ім'ям у KOI8-U повернула ненульовий код"
  exit 1
fi
echo "PASS: ім'я змінної із літер KOI8-U розбирається й працює"

echo "KOI8U-LITERALS-PASS"
