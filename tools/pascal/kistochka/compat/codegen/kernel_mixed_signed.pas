{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_mixed_signed;

{ Змішана знаково-беззнакова арифметика. FPC дає тут знаковий
  результат: QWord(10) + LongInt(-1) = 9, а не 2^64-1. Саме так
  ядро рахує зсуви й лічильники (wsm.memmap). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Q: QWord;
  S: LongInt;
  Code: LongInt;
begin
  Code := 0;

  Q := 10;
  S := -1;
  Q := Q + S;                 { 9 }
  if Q = 9 then
    Code := Code + 1;

  Q := 100;
  S := 5;
  Q := Q * S;                 { 500 }
  if Q = 500 then
    Code := Code + 2;

  S := -7;
  Q := 20;
  Q := Q + S;                 { 13 }
  if Q = 13 then
    Code := Code + 4;

  { Беззнакове з беззнаковим лишається беззнаковим. }
  Q := 10;
  if Q + QWord(5) = 15 then
    Code := Code + 8;

  Halt(Code);
end.
