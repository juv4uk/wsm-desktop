{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_frametime: межі бюджету, обгортання кільця, порожній стан.
  Модуль не змінюється - лише перевіряється. }
program vy_frametime_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frametime;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  I: LongInt;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  { 1. Порожній стан після скидання. }
  FtReset;
  Check(FtCount = 0, 'після скидання кільце порожнє');
  Check(FtTotal = 0, 'після скидання лічильник нульовий');
  Check(FtLast = 0, 'після скидання останній кадр нульовий');
  Check(FtAvg = 0, 'середнє на порожньому кільці не ділить на нуль');
  Check(FtMax = 0, 'максимум на порожньому кільці нульовий');
  Check(FtOver = 0, 'перевищень на порожньому кільці немає');

  { 2. Рівно бюджет - це ще не перевищення. }
  FtReset;
  FtRecord(FtBudgetUs);
  Check(FtOver = 0, 'рівно бюджет не є перевищенням');
  Check(FtLast = FtBudgetUs, 'останній кадр дорівнює записаному');

  { 3. На одну мікросекунду більше - перевищення. }
  FtReset;
  FtRecord(FtBudgetUs + 1);
  Check(FtOver = 1, 'бюджет+1 є перевищенням');

  { 4. Середнє й максимум на відомих числах. }
  FtReset;
  FtRecord(100);
  FtRecord(300);
  Check(FtAvg = 200, 'середнє (100+300)/2 = 200');
  Check(FtMax = 300, 'максимум 300');

  { 5. Обгортання кільця: більше за FtRing не накопичується. }
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(I);
  Check(FtCount = FtRing, 'кільце тримає рівно FtRing кадрів');
  Check(FtTotal = FtRing + 10, 'загальний лічильник рахує всі кадри');
  Check(FtLast = FtRing + 10, 'останній кадр - останній записаний');

  { 6. Нульовий кадр не ламає максимум. }
  FtReset;
  FtRecord(0);
  FtRecord(0);
  Check(FtMax = 0, 'усі нулі дають максимум нуль');
  Check(FtAvg = 0, 'усі нулі дають середнє нуль');

  { 7. Форматування мілісекунд не падає на межах. }
  Check(FtMs(0) <> '', 'FtMs(0) повертає непорожній рядок');
  Check(FtMs(1000) <> '', 'FtMs(1000) повертає непорожній рядок');
  Check(FtMs(1500) <> '', 'FtMs(1500) повертає непорожній рядок');

  WriteLn('vy_frametime selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
