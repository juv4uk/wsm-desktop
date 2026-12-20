{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program integer_widths;
var
  B: Byte; W: Word; L: LongWord; Q: QWord; S: ShortInt; M: SmallInt;
  I: LongInt; J: Int64; Sum: LongInt;
begin
  Sum := 0;
  B := 200; B := B + 100;            { обр╕за╓ться до 44 }
  if B = 44 then Sum := Sum + 1;
  W := 65535; W := W + 2;
  if W = 1 then Sum := Sum + 2;
  L := 1; L := L - 2;
  if L = 4294967295 then Sum := Sum + 4;
  if L > 5 then Sum := Sum + 8;
  Q := 0; Q := Q - 1;
  if Q > 1 then Sum := Sum + 16;
  S := -128; S := S - 1;
  if S = 127 then Sum := Sum + 32;
  M := 32767; M := M + 1;
  if M < 0 then Sum := Sum + 64;
  I := -7; J := I;
  if J div 2 = -3 then Sum := Sum + 1;
  if J mod 2 = -1 then Sum := Sum + 2;
  L := 4000000000; I := L;
  if I < 0 then Sum := Sum + 4;
  L := 3000000000;
  if L + L > 5 then Sum := Sum + 8;
  Q := 10;
  if Q div 3 + Q mod 3 = 4 then Sum := Sum + 16;
  J := 1; J := J shl 40;
  if J > 0 then Sum := Sum + 32;
  L := 256; L := L shr 4;
  if L = 16 then Sum := Sum + 64;
  Halt(Sum);
end.
