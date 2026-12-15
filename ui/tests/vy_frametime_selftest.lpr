{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка вимірювання часу кадрів (vy_frametime).

  Запуск: vy_frametime_stats_selftest --selftest }

program vy_frametime_stats_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frametime;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestEmpty;
begin
  FtReset;
  Check('після скидання кадрів нуль', FtCount = 0, IntToStr(FtCount));
  Check('після скидання всього нуль', FtTotal = 0, IntToStr(FtTotal));
  Check('останній нуль', FtLast = 0, IntToStr(FtLast));
  Check('середній нуль', FtAvg = 0, IntToStr(FtAvg));
  Check('найгірший нуль', FtMax = 0, IntToStr(FtMax));
end;

procedure TestSingle;
begin
  FtReset;
  FtRecord(1000);
  Check('один кадр пораховано', FtCount = 1, IntToStr(FtCount));
  Check('останній дорівнює записаному', FtLast = 1000, IntToStr(FtLast));
  Check('середній одного', FtAvg = 1000, IntToStr(FtAvg));
  Check('найгірший одного', FtMax = 1000, IntToStr(FtMax));
end;

procedure TestAverageAndMax;
begin
  FtReset;
  FtRecord(1000);
  FtRecord(3000);
  FtRecord(2000);
  Check('три кадри', FtCount = 3, IntToStr(FtCount));
  Check('середній 2000', FtAvg = 2000, IntToStr(FtAvg));
  Check('найгірший 3000', FtMax = 3000, IntToStr(FtMax));
  Check('останній 2000', FtLast = 2000, IntToStr(FtLast));
  Check('всього три', FtTotal = 3, IntToStr(FtTotal));
end;

procedure TestZeroAndNegative;
begin
  FtReset;
  { Нульовий і від'ємний час не мають ламати статистику. }
  FtRecord(0);
  FtRecord(-5);
  Check('нуль і від''ємне не збивають лік', FtCount >= 0, IntToStr(FtCount));
  Check('найгірший не від''ємний', FtMax >= 0, IntToStr(FtMax));
end;

procedure TestRingWrap;
var
  I: LongInt;
begin
  FtReset;
  { Переповнюємо кільце: вікно не має перевищити FtRing. }
  for I := 1 to FtRing + 40 do
    FtRecord(1000 + I);
  Check('вікно не більше за кільце', FtCount <= FtRing, IntToStr(FtCount));
  Check('всього більше за кільце', FtTotal = FtRing + 40, IntToStr(FtTotal));
  Check('найгірший це останній запис', FtMax = 1000 + FtRing + 40, IntToStr(FtMax));
end;

procedure TestResetClears;
begin
  FtReset;
  FtRecord(5000);
  FtReset;
  Check('скидання обнуляє лік', FtCount = 0, IntToStr(FtCount));
  Check('скидання обнуляє найгірший', FtMax = 0, IntToStr(FtMax));
end;

procedure TestNowUs;
var
  A, B: Int64;
begin
  A := FtNowUs;
  B := FtNowUs;
  Check('час не спадає', B >= A, IntToStr(A) + '->' + IntToStr(B));
  Check('час не нульовий', A > 0, IntToStr(A));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_frametime_stats_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_frametime: самоперевірка');
  TestEmpty;
  TestSingle;
  TestAverageAndMax;
  TestZeroAndNegative;
  TestRingWrap;
  TestResetClears;
  TestNowUs;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
