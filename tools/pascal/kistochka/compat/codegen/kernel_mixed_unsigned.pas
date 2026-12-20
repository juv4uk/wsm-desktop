{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_mixed_unsigned;

{ Порівняння QWord із 32-бітним операндом. FPC розширює вужчий операнд
  додаванням нулів, а не знака, і порівнює беззнаково. Саме так ядро
  перевіряє межі пакета ACPI (wsm.acpi: Encoded: QWord проти
  Offset - Start: LongWord) - до цієї фікстури Кісточка там відмовляла. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Encoded: QWord;
  Offset, Start, DataLength, Wide: LongWord;
  Signed: LongInt;
  Code: LongInt;
begin
  Code := 0;

  { Обидві межі хибні - як у wsm.acpi. }
  Encoded := 5;
  Start := 2;
  Offset := 3;
  DataLength := 40;
  if (Encoded < Offset - Start) or (Encoded > DataLength - Start) then
    Code := Code + 1;

  { 2^32 більше за 4000000000: беззнаково істинне, знаково теж, але
    саме тут перевіряється, що вужчий операнд не розширено знаком. }
  Encoded := 4294967296;
  Wide := 4000000000;
  if Encoded > Wide then
    Code := Code + 2;

  { 5 > LongInt(-1) у FPC - FALSE: -1 стає $FFFFFFFF, а не $FFFFFFFFFFFFFFFF. }
  Encoded := 5;
  Signed := -1;
  if Encoded > Signed then
    Code := Code + 4;

  { Зворотний порядок операндів: 1 < 4294967296 - істина. }
  Encoded := 4294967296;
  Wide := 1;
  if Wide < Encoded then
    Code := Code + 8;

  Halt(Code);
end.
