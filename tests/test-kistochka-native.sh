#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кісточка мусить видавати не лише Pascal, а й СПРАВЖНІЙ машинний код.
#
# Ланцюг: джерело → x86-64 асемблер → as → ld → статичний бінарник без
# libc → запуск. І поведінка мусить збігтися з тим самим джерелом,
# зібраним FPC.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
FPC=${FPC:-fpc}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

for tool in "$FPC" as ld; do
  command -v "$tool" >/dev/null 2>&1 || { echo "SKIP: немає $tool"; exit 0; }
done

"$FPC" -Mobjfpc -Sh -vewn -CX -XX -Xs -FU"$WORK" -o"$WORK/kistochka" \
  "$ROOT/tools/pascal/kistochka/kistochka.lpr" >"$WORK/build.log" 2>&1 || {
    cat "$WORK/build.log" >&2; echo "FAIL: Кісточка не збирається"; exit 1; }

cat >"$WORK/src.pas" <<'SRC'
program N;
const BASE = 7; MULT = 3;
type TPoint = record X: LongInt; Y: LongInt; end;
var x: LongInt;
var p: TPoint;
var b: array[0..3] of LongInt;
var i: LongInt;
var Small: Byte;
var Flag: Boolean;
function Add(A, B: LongInt): LongInt;
begin Add := A + B; end;
procedure ShowRec(Q: TPoint);
begin
  WriteLn(Q.X);
  WriteLn(Q.Y);
end;
procedure LocalRec;
var R: TPoint;
begin
  R.X := 10;
  R.Y := 20;
  WriteLn(R.X);
  WriteLn(R.Y);
end;
function SumRec(N: LongInt): LongInt;
var A: array[1..3] of LongInt;
begin
  A[1] := N; A[2] := N; A[3] := N;
  if N > 0 then SumRec := A[1] + SumRec(N - 1) else SumRec := 0;
end;
procedure LocalArr;
var A: array[0..4] of LongInt;
var J: LongInt;
begin
  for J := 0 to 4 do A[J] := J * 10;
  WriteLn(A[4]);
end;
procedure Show(V: LongInt);
var T: LongInt;
begin
  T := V * 2;
  WriteLn(T);
end;
function Fact(N: LongInt): LongInt;
begin
  if N <= 1 then Fact := 1 else Fact := N * Fact(N - 1);
end;
begin
  x := 1 + 2 * 3;
  if x > 5 then x := x * 10 else x := 0;
  x := x - 7;
  while x > 100 do x := x - 1;
  p.X := 10;
  p.Y := 32;
  b[0] := p.X + p.Y;
  b[1] := b[0] * 2;
  WriteLn(b[1]);
  x := Add(BASE, MULT);
  WriteLn(x);
  x := Add(20, 22);
  Show(x);
  x := 0;
  for i := 1 to 4 do x := x + i;
  WriteLn(x);
  x := 0;
  for i := 3 downto 1 do x := x + i;
  WriteLn(x);
  WriteLn(Fact(5));
  x := -5;
  WriteLn(x);
  WriteLn(Fact(4), 9);
  x := 1;
  WriteLn(x and 0, x or 0, not 0);
  x := -8;
  WriteLn(x shr 1);
  Small := 200;
  Small := Small + 100;
  WriteLn(Small);
  p.X := 3;
  p.Y := 4;
  ShowRec(p);
  x := -1;
  WriteLn(LongWord(x));
  WriteLn(Byte(300));
  LocalRec;
  Flag := True;
  if not Flag then WriteLn(1) else WriteLn(0);
  LocalArr;
  WriteLn(SumRec(3));
  x := 0;
  repeat x := x + 1; until x >= 5;
  WriteLn(x);
  case x of
    1: x := 100;
    2..400: x := 200;
  else
    x := 300;
  end;
  WriteLn(x);
end.
SRC

"$WORK/kistochka" --asm "$WORK/src.pas" >"$WORK/out.s" 2>"$WORK/asm.err" || {
  cat "$WORK/asm.err" >&2; echo "FAIL: бекенд відмовив"; exit 1; }

as --64 -o "$WORK/out.o" "$WORK/out.s" || {
  echo "FAIL: асемблер не прийняв вивід Кісточки" >&2; exit 1; }
ld -o "$WORK/native" "$WORK/out.o" || {
  echo "FAIL: лінкер не зібрав бінарник" >&2; exit 1; }

"$WORK/native" >"$WORK/native.out" 2>&1 || { echo "FAIL: нативний бінарник упав"; exit 1; }

"$FPC" -Mobjfpc -Sh -FU"$WORK" -o"$WORK/ref" "$WORK/src.pas" >"$WORK/ref.log" 2>&1 || {
  cat "$WORK/ref.log" >&2; echo "FAIL: еталон не збирається"; exit 1; }
"$WORK/ref" >"$WORK/ref.out" 2>&1 || { echo "FAIL: еталон упав"; exit 1; }

if ! diff -q "$WORK/ref.out" "$WORK/native.out" >/dev/null; then
  echo "FAIL: нативна поведінка розійшлася" >&2
  echo "--- еталон ---" >&2; cat "$WORK/ref.out" >&2
  echo "--- Кісточка ---" >&2; cat "$WORK/native.out" >&2
  exit 1
fi

size=$(wc -c <"$WORK/native")
echo "PASS: Кісточка → x86-64 → as → ld → бінарник $size байт, поведінка збігається"
