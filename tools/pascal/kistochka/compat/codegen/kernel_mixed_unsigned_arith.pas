{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_mixed_unsigned_arith;

{ QWord і 32-бітний операнд в АРИФМЕТИЦІ. FPC рахує таку суму в
  беззнаковому 64: QWord(0) + LongInt(-1) = High(QWord), 0 + (-1) >= 0 -
  істина, ділення теж беззнакове. Тому результат - QWord, і порівняння з
  QWord беззнакове. Стіна: ui/src/vy_fat.pas:196,
  `if (Table + At div SectorBytes >= DiskSectors)` (Table, DiskSectors:
  QWord; At: LongWord) - Кісточка відмовляла ceUnsupported, бо сума
  QWord + LongWord ставала знаковою. QWord з Int64 (64 біти) лишається
  знаковим: 0 + Int64(-1) >= 0 - хибне. }

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

var
  Table, DiskSectors: QWord;
  At: LongWord;
  Small: Byte;
  Half: Word;
  Signed: LongInt;
  Big: Int64;
  Code: LongInt;
begin
  Code := 0;

  { Стіна vy_fat: LongWord у сумі з QWord не робить суму знаковою. }
  Table := 4096;
  At := 1024;
  DiskSectors := 8;
  if Table + At div 512 >= DiskSectors then
    Code := Code + 1;

  { Сума дорівнює межі - порівняння >= істинне. }
  Table := 7;
  At := 1;
  DiskSectors := 8;
  if Table + At >= DiskSectors then
    Code := Code + 2;

  { Беззнаковий обіг: 0 - LongWord(1) = High(QWord), а не -1. }
  Table := 0;
  At := 1;
  if Table - At = High(QWord) then
    Code := Code + 4;

  { 0 + LongInt(-1) = High(QWord), і >= 0 - істина (беззнаково). }
  Table := 0;
  Signed := -1;
  if (Table + Signed = High(QWord)) and (Table + Signed >= 0) then
    Code := Code + 8;

  { Byte і Word - теж беззнакові в сумі з QWord. }
  Table := 0;
  Small := 1;
  if Table - Small = High(QWord) then
    Code := Code + 16;
  Table := 0;
  Half := 1;
  if Table - Half = High(QWord) then
    Code := Code + 32;

  { Ділення беззнакове: High(QWord) div LongWord(1) = High(QWord). }
  Table := High(QWord);
  At := 1;
  if Table div At = High(QWord) then
    Code := Code + 64;

  { QWord + Int64 лишається знаковим: 0 + (-1) >= 0 - хибне. }
  Table := 0;
  Big := -1;
  if not (Table + Big >= 0) then
    Code := Code + 128;

  Halt(Code);
end.
