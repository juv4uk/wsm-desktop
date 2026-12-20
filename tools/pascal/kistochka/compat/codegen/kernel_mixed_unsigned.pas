{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_mixed_unsigned;

{ Пор╕вняння QWord ╕з 32-б╕тним операндом. FPC розширю╓ вужчий операнд
  додаванням нул╕в, а не знака, ╕ пор╕вню╓ беззнаково. Саме так ядро
  перев╕ря╓ меж╕ пакета ACPI (wsm.acpi: Encoded: QWord проти
  Offset - Start: LongWord) - до ц╕╓╖ ф╕кстури К╕сточка там в╕дмовляла. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Encoded: QWord;
  Offset, Start, DataLength, Wide: LongWord;
  Signed: LongInt;
  Code: LongInt;
begin
  Code := 0;

  { Обидв╕ меж╕ хибн╕ - як у wsm.acpi. }
  Encoded := 5;
  Start := 2;
  Offset := 3;
  DataLength := 40;
  if (Encoded < Offset - Start) or (Encoded > DataLength - Start) then
    Code := Code + 1;

  { 2^32 б╕льше за 4000000000: беззнаково ╕стинне, знаково теж, але
    саме тут перев╕ря╓ться, що вужчий операнд не розширено знаком. }
  Encoded := 4294967296;
  Wide := 4000000000;
  if Encoded > Wide then
    Code := Code + 2;

  { 5 > LongInt(-1) у FPC - FALSE: -1 ста╓ $FFFFFFFF, а не $FFFFFFFFFFFFFFFF. }
  Encoded := 5;
  Signed := -1;
  if Encoded > Signed then
    Code := Code + 4;

  { Зворотний порядок операнд╕в: 1 < 4294967296 - ╕стина. }
  Encoded := 4294967296;
  Wide := 1;
  if Wide < Encoded then
    Code := Code + 8;

  Halt(Code);
end.
