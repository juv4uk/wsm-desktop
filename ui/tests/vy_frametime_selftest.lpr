{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_frametime: меж╕ бюджету, обгортання к╕льця, порожн╕й стан.
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться. }
program vy_frametime_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  { 1. Порожн╕й стан п╕сля скидання. }
  FtReset;
  Check(FtCount = 0, 'п╕сля скидання к╕льце порожн╓');
  Check(FtTotal = 0, 'п╕сля скидання л╕чильник нульовий');
  Check(FtLast = 0, 'п╕сля скидання останн╕й кадр нульовий');
  Check(FtAvg = 0, 'середн╓ на порожньому к╕льц╕ не д╕лить на нуль');
  Check(FtMax = 0, 'максимум на порожньому к╕льц╕ нульовий');
  Check(FtOver = 0, 'перевищень на порожньому к╕льц╕ нема╓');

  { 2. Р╕вно бюджет - це ще не перевищення. }
  FtReset;
  FtRecord(FtBudgetUs);
  Check(FtOver = 0, 'р╕вно бюджет не ╓ перевищенням');
  Check(FtLast = FtBudgetUs, 'останн╕й кадр дор╕вню╓ записаному');

  { 3. На одну м╕кросекунду б╕льше - перевищення. }
  FtReset;
  FtRecord(FtBudgetUs + 1);
  Check(FtOver = 1, 'бюджет+1 ╓ перевищенням');

  { 4. Середн╓ й максимум на в╕домих числах. }
  FtReset;
  FtRecord(100);
  FtRecord(300);
  Check(FtAvg = 200, 'середн╓ (100+300)/2 = 200');
  Check(FtMax = 300, 'максимум 300');

  { 5. Обгортання к╕льця: б╕льше за FtRing не накопичу╓ться. }
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(I);
  Check(FtCount = FtRing, 'к╕льце трима╓ р╕вно FtRing кадр╕в');
  Check(FtTotal = FtRing + 10, 'загальний л╕чильник раху╓ вс╕ кадри');
  Check(FtLast = FtRing + 10, 'останн╕й кадр - останн╕й записаний');

  { 6. Нульовий кадр не лама╓ максимум. }
  FtReset;
  FtRecord(0);
  FtRecord(0);
  Check(FtMax = 0, 'ус╕ нул╕ дають максимум нуль');
  Check(FtAvg = 0, 'ус╕ нул╕ дають середн╓ нуль');

  { 7. Форматування м╕л╕секунд не пада╓ на межах. }
  Check(FtMs(0) <> '', 'FtMs(0) поверта╓ непорожн╕й рядок');
  Check(FtMs(1000) <> '', 'FtMs(1000) поверта╓ непорожн╕й рядок');
  Check(FtMs(1500) <> '', 'FtMs(1500) поверта╓ непорожн╕й рядок');

  WriteLn('vy_frametime selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
