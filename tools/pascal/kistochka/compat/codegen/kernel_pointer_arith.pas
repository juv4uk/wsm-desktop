{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_pointer_arith;

{ Арифметика вказ╕вник╕в: P + N ╕ P - N зсувають на N байт╕в.
  Саме так ядро обходить таблицю рег╕он╕в (wsm.memmap):
  Regions + PtrUInt(I) * WSM_MEMMAP_REGION_BYTES. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TBytes = array[0..7] of Byte;
  TWords = array[0..3] of LongInt;

var
  Buf: TBytes;
  Words: TWords;
  Q, R: PByte;
  V, W: ^LongInt;
  I: LongInt;
  Code: LongInt;
begin
  for I := 0 to 7 do
    Buf[I] := I * 10;
  Words[0] := 100;
  Words[1] := 200;

  Q := @Buf[0];
  Code := 0;

  R := Q + 3;
  if R^ = 30 then
    Code := Code + 1;

  R := Q + 5;
  R := R - 2;
  if R^ = 30 then
    Code := Code + 2;

  { Зсув на зм╕нну величину. }
  I := 7;
  R := Q + I;
  if R^ = 70 then
    Code := Code + 4;

  { Зсув на нуль не руха╓. }
  R := Q + 0;
  if R^ = 0 then
    Code := Code + 8;

  { Масштабування: ^LongInt + 1 зсува╓ на 4 байти, а не на один.
    Це ╕ було причиною, чому refuse_pointer_arith ╕снував: без
    масштабування зсув типового вказ╕вника був би неправильний. }
  W := @Words[0];
  V := W + 1;
  if V^ = 200 then
    Code := Code + 16;

  Halt(Code);
end.
