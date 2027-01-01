{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm_arith: арифметика, порівняння й зсуви i32/i64 для рушія WASM.

  Окремо від vy_wasm_exec: ці функції не знають ні про інструкції, ні про стек,
  ні про пам'ять — лише числа. Чиста логіка: без SysUtils, без файлів, без
  винятків, щоб той самий код збирався і на хості, і під x86_64-embedded у ядрі.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm_arith;

interface

uses
  vy_wasm_types;


function IntStr(V: LongInt): string;
function SExt(V: QWord; Bits: LongInt): QWord;
function Sar64(V: QWord; N: LongInt): QWord;
function Sgn(A: QWord; Wide: Boolean): Int64;
{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; var R: QWord): TWasmTrap;
{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;

implementation

{$POINTERMATH ON}

function IntStr(V: LongInt): string;
begin
  Str(V, IntStr);
end;

{ ---------------------------------------------------------------- числа }

{ Значення на стеку 64-бітні. i32 лежить розширений нулями (старші 32 біти завжди 0). }

function SExt(V: QWord; Bits: LongInt): QWord;
begin
  if Bits >= 64 then
  begin
    SExt := V;
    Exit;
  end;
  if ((V shr (Bits - 1)) and 1) <> 0 then
    SExt := V or (High(QWord) shl Bits)
  else
    SExt := V and ((QWord(1) shl Bits) - 1);
end;

function Sar64(V: QWord; N: LongInt): QWord;
begin
  if N = 0 then
  begin
    Sar64 := V;
    Exit;
  end;
  Sar64 := V shr N;
  if V >= QWord($8000000000000000) then
    Sar64 := Sar64 or (High(QWord) shl (64 - N));
end;

function Sgn(A: QWord; Wide: Boolean): Int64;
begin
  if Wide then
    Sgn := Int64(A)
  else
    Sgn := Int64(LongInt(LongWord(A)));
end;

{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
var
  SA, SB: Int64;
  R: Boolean;
begin
  if not Wide then
  begin
    A := A and $FFFFFFFF;
    B := B and $FFFFFFFF;
  end;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  case K of
    0: R := A = B;
    1: R := A <> B;
    2: R := SA < SB;
    3: R := A < B;
    4: R := SA > SB;
    5: R := A > B;
    6: R := SA <= SB;
    7: R := A <= B;
    8: R := SA >= SB;
  else
    R := A >= B;
  end;
  if R then
    CmpOp := 1
  else
    CmpOp := 0;
end;

{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; var R: QWord): TWasmTrap;
var
  Mask: QWord;
  Bits, N: LongInt;
  SA, SB, MinS: Int64;
begin
  BinOp := wtNone;
  R := 0;
  if Wide then
  begin
    Mask := High(QWord);
    Bits := 64;
    MinS := Low(Int64);
  end
  else
  begin
    Mask := $FFFFFFFF;
    Bits := 32;
    MinS := -2147483648;
  end;
  A := A and Mask;
  B := B and Mask;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  N := LongInt(B and QWord(Bits - 1));
  case K of
    0: R := (A + B) and Mask;
    1: R := (A - B) and Mask;
    2: R := (A * B) and Mask;
    3:
      if SB = 0 then
        BinOp := wtDivZero
      else if (SA = MinS) and (SB = -1) then
        BinOp := wtOverflow
      else
        R := QWord(SA div SB) and Mask;
    4:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A div B;
    5:
      if SB = 0 then
        BinOp := wtDivZero
      else if SB = -1 then
        R := 0
      else
        R := QWord(SA mod SB) and Mask;
    6:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A mod B;
    7: R := A and B;
    8: R := A or B;
    9: R := A xor B;
    10: R := (A shl N) and Mask;
    11: R := Sar64(QWord(SA), N) and Mask;
    12: R := A shr N;
    13:
      if N = 0 then
        R := A
      else
        R := ((A shl N) or (A shr (Bits - N))) and Mask;
    14:
      if N = 0 then
        R := A
      else
        R := ((A shr N) or (A shl (Bits - N))) and Mask;
  end;
end;

{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;
var
  Bits, N, C: LongInt;
begin
  if Wide then
    Bits := 64
  else
  begin
    Bits := 32;
    A := A and $FFFFFFFF;
  end;
  C := 0;
  case K of
    0:
      begin
        for N := Bits - 1 downto 0 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
    1:
      begin
        for N := 0 to Bits - 1 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
  else
    for N := 0 to Bits - 1 do
      if ((A shr N) and 1) <> 0 then
        Inc(C);
  end;
  UnOp := QWord(C);
end;

end.
