{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Зсуви: змінна довжина, Byte/Word, LongInt/LongWord/QWord. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_shifts;
var
  B: Byte;
  W: Word;
  L: LongInt;
  U: LongWord;
  Q: QWord;
  I, Sum: LongInt;

function Hex(V: LongWord; I: LongInt): LongInt;
begin
  Result := LongInt((V shr (I * 4)) and $F);
end;

function BcdToBin(X: Byte): LongInt;
begin
  Result := (X shr 4) * 10 + (X and $0F);
end;

begin
  if Hex($1234ABCD, 0) <> 13 then Halt(1);
  if Hex($1234ABCD, 3) <> 10 then Halt(2);
  if Hex($1234ABCD, 7) <> 1 then Halt(3);
  if BcdToBin($59) <> 59 then Halt(4);
  B := 200;
  I := 1;
  if (B shl I) <> 400 then Halt(5);
  if (B shr (I + 2)) <> 25 then Halt(6);
  W := $FFFF;
  if (W shr 8) <> 255 then Halt(7);
  if (W shl 4) <> $FFFF0 then Halt(8);
  U := $80000001;
  I := 31;
  if (U shr I) <> 1 then Halt(9);
  if (U shl 1) <> 2 then Halt(10);
  L := 1;
  I := 30;
  if (L shl I) <> $40000000 then Halt(11);
  Q := 1;
  I := 40;
  if (Q shl I) <> $10000000000 then Halt(12);
  if (Q shl I) shr (I - 8) <> 256 then Halt(13);
  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + LongInt(($F0F0F0F0 shr (I * 4)) and $F);
  if Sum <> 60 then Halt(14);
  Halt(40);
end.
