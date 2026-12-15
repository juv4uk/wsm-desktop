{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест системних піктограм 32x32: геометрія, прозорість, інверсія й межі. }
program vy_system_symbols_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_system_symbols;

var
  F: TFrame;
  Failures, I, X, Y, Ink, BlackCount: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Failures := 0;

  Check(SystemSymbolSize = 32, 'розмір системних піктограм 32x32');
  Check(SystemSymbolCount = 12, 'кількість системних піктограм');
  Check(SystemSymbolName(SystemComputer) = 'Система', 'назва «Система»');
  Check(SystemSymbolName(SystemLanguage) = 'Мова', 'назва «Мова»');
  Check(SystemSymbolName(SystemUsers) = 'Користувачі', 'назва «Користувачі»');
  Check(SystemSymbolName(-1) = '', 'від''ємний індекс відхиляється');
  Check(SystemSymbolName(SystemSymbolCount) = '', 'індекс за межею відхиляється');
  Check(SystemSymbolInkCount(-1) = 0, 'лічильник відхиляє від''ємний індекс');
  Check(SystemSymbolInkCount(SystemSymbolCount) = 0,
    'лічильник відхиляє індекс за межею');

  { Кожна піктограма мусить малюватися в межах свого полотна. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Check(SystemSymbolName(I) <> '', 'кожна піктограма має українську назву');
    Ink := SystemSymbolInkCount(I);
    Check((Ink >= 24) and (Ink <= 500), 'піктограма має виразну кількість пікселів');
  end;

  { Прозорий кут не стирає вже намальований вміст. }
  FrameInit(F, 40, 40);
  FrameSet(F, 4, 4, True);
  DrawSystemSymbol(F, 4, 4, SystemComputer, False);
  Check(FrameGet(F, 4, 4), 'прозорий піксель не змінює попередній фон');

  { На вибраному темному тлі інверсія малює білі штрихи. }
  FrameInit(F, 32, 32);
  for Y := 0 to 31 do
    for X := 0 to 31 do
      FrameSet(F, X, Y, True);
  DrawSystemSymbol(F, 0, 0, SystemPower, True);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = (32 * 32) - SystemSymbolInkCount(SystemPower),
    'інверсія малює світлий знак без заливки прозорого фону');

  { Кадр сам відсікає частину малюнка, що виходить за межі. }
  FrameInit(F, 16, 16);
  DrawSystemSymbol(F, -16, -16, SystemComputer, False);
  BlackCount := 0;
  for Y := 0 to 15 do
    for X := 0 to 15 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check((BlackCount > 0) and
    (BlackCount < SystemSymbolInkCount(SystemComputer)),
    'малюнок обрізається по межах кадру');

  { Невідомий знак не повинен змінювати кадр. }
  FrameInit(F, 32, 32);
  DrawSystemSymbol(F, 0, 0, -1, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = 0, 'невідомий індекс нічого не малює');

  WriteLn('vy_system_symbols selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
