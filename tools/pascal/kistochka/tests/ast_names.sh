#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожен вид вузла AST має назву в WriteNodeKind.
#
# Перевірка статична, без збирання й без прогону: властивість стосується
# тексту двох файлів, а не поведінки бінарника. Спершу я пробував гнати
# --ast на фікстурі, але дамп не показує всі види (типи й літерали множин
# у нього не потрапляють), і вартовий падав на власній фікстурі, а не на
# дефекті. Статична звірка ловить саме те, що треба: пропущену назву.

set -eu

here=$(dirname "$0")
root=$here/..
ast=$root/kistochka_ast.pas
drv=$root/kistochka.lpr

[ -f "$ast" ] || { echo "FAIL: немає $ast"; exit 1; }
[ -f "$drv" ] || { echo "FAIL: немає $drv"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Значення переліку TAstNodeKind.
sed -n '/TAstNodeKind = (/,/);/p' "$ast" |
  tr -d ' ' | tr ',' '\n' | grep '^ak' | sed 's/[;)]//g' | sort -u >"$work/enum.txt"

# Назви, які WriteNodeKind справді друкує.
sed -n '/procedure WriteNodeKind/,/^end;/p' "$drv" |
  grep -oE "ak[A-Za-z]+" | sort -u >"$work/named.txt"

[ -s "$work/enum.txt" ] || { echo "FAIL: перелік TAstNodeKind не знайдено"; exit 1; }

missing=$(comm -23 "$work/enum.txt" "$work/named.txt")
if [ -n "$missing" ]; then
  echo "FAIL: види вузлів без назви в WriteNodeKind:"
  echo "$missing" | sed 's/^/  /'
  exit 1
fi

echo "AST-NAMES-PASS: $(wc -l <"$work/enum.txt" | tr -d ' ') видів вузлів, усі названі"
