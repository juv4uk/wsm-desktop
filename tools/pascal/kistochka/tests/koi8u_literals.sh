#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевіряє кодову сторінку й семантику KOI8-U через виконання програм.
# Аргументи: <кісточка>
set -eu

if [ "$#" -lt 1 ]; then
  echo "SKIP: не передано шлях до Кісточки"
  exit 0
fi
kistochka=$1
if [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi

script_dir=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# KOI8-U bytes for "Привіт" and "ґанок" (RFC 2319). These bytes form source
# literals; the test result comes only from executing the compiled program.
lit='\320\322\311\327\246\324'
lit2='\255\301\316\317\313'

emit_char_check() {
  variable=$1
  index=$2
  encoded=$3
  code=$4
  printf "  if %s[%s] <> '%b' then Halt(%s);\n" "$variable" "$index" "$encoded" "$code"
}

check_variant() {
  variant=$1
  name=$(printf '%s' "$variant" | tr -cd 'A-Za-z0-9')
  src=$work/ku_$name.pas
  {
    printf 'program koi8u_%s;\n' "$name"
    printf '{$mode objfpc}{$H-}{$codepage %s}\n' "$variant"
    printf '{ ASCII comment: KOI8-U source follows. }\n'
    printf 'var S, T: PChar;\n'
    printf 'begin\n'
    printf "  S := '%b';\n" "$lit"
    printf "  T := '%b';\n" "$lit2"
    emit_char_check S 0 '\320' 1
    emit_char_check S 1 '\322' 2
    emit_char_check S 2 '\311' 3
    emit_char_check S 3 '\327' 4
    emit_char_check S 4 '\246' 5
    emit_char_check S 5 '\324' 6
    printf '  if S[6] <> #0 then Halt(7);\n'
    emit_char_check T 0 '\255' 8
    emit_char_check T 1 '\301' 9
    emit_char_check T 2 '\316' 10
    emit_char_check T 3 '\317' 11
    emit_char_check T 4 '\313' 12
    printf '  if T[5] <> #0 then Halt(13);\n'
    printf '  Halt(0);\n'
    printf 'end.\n'
  } > "$src"

  if ! "$kistochka" -o "$work/ku_$name" "$src" >"$work/$name.log" 2>&1; then
    cat "$work/$name.log"
    echo "FAIL: Кісточка не прийняла джерело з \$codepage $variant"
    exit 1
  fi
  if ! "$work/ku_$name" >/dev/null 2>&1; then
    echo "FAIL: виконання KOI8-U програми з \$codepage $variant завершилося помилкою"
    exit 1
  fi
  echo "PASS: \$codepage $variant — українські Char-літерали перевірені виконанням"
}

check_variant koi8u
check_variant KOI8U
check_variant koi8-u
check_variant cp21866

# Негативний контроль: останній байт навмисно інший за KOI8-U «т».
src=$work/bad.pas
{
  printf 'program koi8u_bad;\n'
  printf '{$mode objfpc}{$H-}{$codepage koi8u}\n'
  printf 'var S: PChar;\n'
  printf 'begin\n'
  printf "  S := '%b';\n" '\320\322\311\327\246\325'
  printf "  if S[5] = '%b' then Halt(1);\n" '\324'
  printf '  Halt(0);\n'
  printf 'end.\n'
} > "$src"
if ! "$kistochka" -o "$work/bad" "$src" >"$work/bad.log" 2>&1; then
  cat "$work/bad.log"
  echo 'FAIL: негативний KOI8-U контроль не зібрався'
  exit 1
fi
if ! "$work/bad" >/dev/null 2>&1; then
  echo 'FAIL: негативний KOI8-U контроль неправильно розпізнав різні символи'
  exit 1
fi
echo 'PASS: виконання розрізняє навмисно змінений KOI8-U символ'

# The same source fixture is also run by codegen.sh against FPC and Kistochka.
fixture=$script_dir/../compat/codegen/kernel_koi8u_runtime.pas
if ! "$kistochka" -o "$work/koi8u-runtime" "$fixture" >"$work/runtime.log" 2>&1; then
  cat "$work/runtime.log"
  echo 'FAIL: Кісточка не зібрала KOI8-U runtime fixture'
  exit 1
fi
if ! "$work/koi8u-runtime" >/dev/null 2>&1; then
  echo 'FAIL: KOI8-U runtime fixture повернула ненульовий код'
  exit 1
fi
echo 'PASS: окрема KOI8-U fixture успішно виконалася'
echo 'KOI8U-LITERALS-PASS'
