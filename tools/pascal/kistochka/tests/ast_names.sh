#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Дамп AST не має друкувати вид вузла порожнім.
#
# WriteNodeKind перелічує види вузлів руками. Коли в TAstNodeKind додають
# новий вид, а назву забувають, дамп мовчки друкує порожнечу — і це не
# видно ні в тестах, ні в очах. Цей вартовий ловить саме такий пропуск.

set -eu

here=$(dirname "$0")
root=$here/..
bin=${1:-$root/kistochka}
[ -x "$bin" ] || { echo "FAIL: немає зібраного $bin"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Один файл, що дає в AST усі чотири види, яких колись не було в дампі:
# рядковий літерал, процедурний тип, тип множини й літерал множини.
cat >"$work/names.pas" <<'PAS'
program names;
{$mode objfpc}{$H-}
type
  TProc = procedure(X: LongInt);
  TSet = set of 0..7;
var
  S: string[16];
  P: TProc;
  M: TSet;
begin
  S := 'ok';
  M := [1, 2];
  P := nil;
  if (S = 'ok') and (1 in M) then
    Halt(0);
  Halt(1);
end.
PAS

"$bin" --ast "$work/names.pas" >"$work/dump.txt" 2>&1 || true

fail=0
for name in akStringLiteral akProceduralType akSetType akSetLiteral; do
  if ! grep -q "$name" "$work/dump.txt"; then
    echo "FAIL: у дампі немає $name"
    fail=1
  fi
done

# Порожня назва виглядає як "ak " або "ak," — тобто ak без імені.
if grep -qE 'ak([^A-Za-z]|$)' "$work/dump.txt"; then
  echo "FAIL: у дампі є вид вузла без назви"
  grep -nE 'ak([^A-Za-z]|$)' "$work/dump.txt" | head -3
  fail=1
fi

[ "$fail" = 0 ] || exit 1
echo "AST-NAMES-PASS: усі чотири види названі, порожніх немає"
