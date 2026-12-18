#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожен вид вузла AST ма╓ назву в WriteNodeKind.
#
# Перев╕рка статична, без збирання й без прогону: властив╕сть стосу╓ться
# тексту двох файл╕в, а не повед╕нки б╕нарника. Спершу я пробував гнати
# --ast на ф╕кстур╕, але дамп не показу╓ вс╕ види (типи й л╕терали множин
# у нього не потрапляють), ╕ вартовий падав на власн╕й ф╕кстур╕, а не на
# дефект╕. Статична зв╕рка ловить саме те, що треба: пропущену назву.

set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

here=$(dirname "$0")
root=$here/..
ast=$root/kistochka_ast.pas
drv=$root/kistochka.lpr

[ -f "$ast" ] || { echo "FAIL: нема╓ $ast"; exit 1; }
[ -f "$drv" ] || { echo "FAIL: нема╓ $drv"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Значення перел╕ку TAstNodeKind.
sed -n '/TAstNodeKind = (/,/);/p' "$ast" |
  tr -d ' ' | tr ',' '\n' | grep '^ak' | sed 's/[;)]//g' | sort -u >"$work/enum.txt"

# Назви, як╕ WriteNodeKind справд╕ друку╓.
sed -n '/procedure WriteNodeKind/,/^end;/p' "$drv" |
  grep -oE "ak[A-Za-z]+" | sort -u >"$work/named.txt"

[ -s "$work/enum.txt" ] || { echo "FAIL: перел╕к TAstNodeKind не знайдено"; exit 1; }

missing=$(comm -23 "$work/enum.txt" "$work/named.txt")
if [ -n "$missing" ]; then
  echo "FAIL: види вузл╕в без назви в WriteNodeKind:"
  echo "$missing" | sed 's/^/  /'
  exit 1
fi

echo "AST-NAMES-PASS: $(wc -l <"$work/enum.txt" | tr -d ' ') вид╕в вузл╕в, ус╕ назван╕"
