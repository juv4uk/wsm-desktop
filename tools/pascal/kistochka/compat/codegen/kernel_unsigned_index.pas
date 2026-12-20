{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_unsigned_index;

{ Індекс масиву беззнакового типу. Ядро індексує так бітову карту:
  BlockMap[ByteIndex], де ByteIndex: PtrUInt (wsm.kheap, рядок 74). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Map: array[0..7] of Byte;
  Index: PtrUInt;
  Wide: QWord;
  Code: LongInt;
begin
  Map[0] := 10;
  Map[3] := 42;
  Map[7] := 70;

  Code := 0;
  Index := 3;
  if Map[Index] = 42 then
    Code := Code + 1;

  Wide := 7;
  if Map[Wide] = 70 then
    Code := Code + 2;

  Index := 0;
  Map[Index] := 11;
  if Map[0] = 11 then
    Code := Code + 4;

  { Знаковий індекс працює як раніше. }
  if Map[LongInt(3)] = 42 then
    Code := Code + 8;

  Halt(Code);
end.
