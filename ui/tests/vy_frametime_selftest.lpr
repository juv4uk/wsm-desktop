{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_frametime: меж╕ бюджету, обгортання к╕льця, порожн╕й стан.
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться. }
program vy_frametime_selftest;

{$mode objfpc}{$H+}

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
  Failures := 0;

  { 1. Порожн╕й стан п╕сля скидання. }
  FtReset;
  Check(FtCount = 0, #$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$CB#$A6#$CC#$D8#$C3#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'');
  Check(FtTotal = 0, #$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA'');
  Check(FtLast = 0, #$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA'');
  Check(FtAvg = 0, #$D3#$C5#$D2#$C5#$C4#$CE#$A4' '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CB#$A6#$CC#$D8#$C3#$A6' '#$CE#$C5' '#$C4#$A6#$CC#$C9#$D4#$D8' '#$CE#$C1' '#$CE#$D5#$CC#$D8'');
  Check(FtMax = 0, #$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CB#$A6#$CC#$D8#$C3#$A6' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA'');
  Check(FtOver = 0, #$D0#$C5#$D2#$C5#$D7#$C9#$DD#$C5#$CE#$D8' '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CB#$A6#$CC#$D8#$C3#$A6' '#$CE#$C5#$CD#$C1#$A4'');

  { 2. Р╕вно бюджет - це ще не перевищення. }
  FtReset;
  FtRecord(FtBudgetUs);
  Check(FtOver = 0, #$D2#$A6#$D7#$CE#$CF' '#$C2#$C0#$C4#$D6#$C5#$D4' '#$CE#$C5' '#$A4' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$C5#$CE#$CE#$D1#$CD'');
  Check(FtLast = FtBudgetUs, #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5'');

  { 3. На одну м╕кросекунду б╕льше - перевищення. }
  FtReset;
  FtRecord(FtBudgetUs + 1);
  Check(FtOver = 1, #$C2#$C0#$C4#$D6#$C5#$D4'+1 '#$A4' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$C5#$CE#$CE#$D1#$CD'');

  { 4. Середн╓ й максимум на в╕домих числах. }
  FtReset;
  FtRecord(100);
  FtRecord(300);
  Check(FtAvg = 200, #$D3#$C5#$D2#$C5#$C4#$CE#$A4' (100+300)/2 = 200');
  Check(FtMax = 300, #$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' 300');

  { 5. Обгортання к╕льця: б╕льше за FtRing не накопичу╓ться. }
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(I);
  Check(FtCount = FtRing, #$CB#$A6#$CC#$D8#$C3#$C5' '#$D4#$D2#$C9#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' FtRing '#$CB#$C1#$C4#$D2#$A6#$D7'');
  Check(FtTotal = FtRing + 10, #$DA#$C1#$C7#$C1#$CC#$D8#$CE#$C9#$CA' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D2#$C1#$C8#$D5#$A4' '#$D7#$D3#$A6' '#$CB#$C1#$C4#$D2#$C9'');
  Check(FtLast = FtRing + 10, #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2' - '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$C9#$CA'');

  { 6. Нульовий кадр не лама╓ максимум. }
  FtReset;
  FtRecord(0);
  FtRecord(0);
  Check(FtMax = 0, #$D5#$D3#$A6' '#$CE#$D5#$CC#$A6' '#$C4#$C1#$C0#$D4#$D8' '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' '#$CE#$D5#$CC#$D8'');
  Check(FtAvg = 0, #$D5#$D3#$A6' '#$CE#$D5#$CC#$A6' '#$C4#$C1#$C0#$D4#$D8' '#$D3#$C5#$D2#$C5#$C4#$CE#$A4' '#$CE#$D5#$CC#$D8'');

  { 7. Форматування м╕л╕секунд не пада╓ на межах. }
  Check(FtMs(0) <> '', 'FtMs(0) '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'');
  Check(FtMs(1000) <> '', 'FtMs(1000) '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'');
  Check(FtMs(1500) <> '', 'FtMs(1500) '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'');

  WriteLn('vy_frametime selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
