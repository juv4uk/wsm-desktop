{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_galaxy: межі яскравості, туман, детермінізм, хибні входи.
  Модуль не змінюється — лише перевіряється.

  Запуск: vy_galaxy_selftest --selftest }

program vy_galaxy_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Math, vy_galaxy;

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

procedure TestFogBounds;
begin
  { Smooth(6, 16, Z): на межах рівно 0 і 1, поза межами притискається. }
  Check('туман на Z=6 нульовий', Abs(GalaxyFog(6)) < 1e-9, FloatToStr(GalaxyFog(6)));
  Check('туман на Z=16 одиниця', Abs(GalaxyFog(16) - 1) < 1e-9, FloatToStr(GalaxyFog(16)));
  Check('туман нижче Z=6 нульовий', Abs(GalaxyFog(0)) < 1e-9, FloatToStr(GalaxyFog(0)));
  Check('туман вище Z=16 одиниця', Abs(GalaxyFog(40) - 1) < 1e-9, FloatToStr(GalaxyFog(40)));
  Check('туман посередині близько 0.5', Abs(GalaxyFog(11) - 0.5) < 0.01,
    FloatToStr(GalaxyFog(11)));
end;

procedure TestFogMonotonic;
var
  Z: LongInt;
  Prev, Cur: Double;
  Ok: Boolean;
begin
  Prev := GalaxyFog(6);
  Ok := True;
  for Z := 7 to 16 do
  begin
    Cur := GalaxyFog(Z);
    if Cur < Prev - 1e-9 then
      Ok := False;
    Prev := Cur;
  end;
  Check('туман не спадає з віддаллю', Ok);
end;

procedure TestLumRange;
var
  R, U: Double;
  Ok, Finite: Boolean;
begin
  Ok := True;
  Finite := True;
  R := -30;
  while R <= 30 do
  begin
    U := -30;
    while U <= 30 do
    begin
      if (GalaxyLum(R, U) < 0) or (GalaxyLum(R, U) > 1.6 + 1e-9) then
        Ok := False;
      if IsNan(GalaxyLum(R, U)) or IsInfinite(GalaxyLum(R, U)) then
        Finite := False;
      U := U + 2.5;
    end;
    R := R + 2.5;
  end;
  Check('яскравість у межах 0..1.6', Ok);
  Check('яскравість скінченна всюди', Finite);
end;

procedure TestLumCentre;
begin
  { Центр має бути найяскравішим місцем. }
  Check('центр яскравіший за край',
    GalaxyLum(0, 0) > GalaxyLum(25, 25),
    FloatToStr(GalaxyLum(0, 0)) + ' vs ' + FloatToStr(GalaxyLum(25, 25)));
  Check('центр не нульовий', GalaxyLum(0, 0) > 0, FloatToStr(GalaxyLum(0, 0)));
end;

procedure TestBgApply;
begin
  Check('режим 0 приймається', BgApply(0, False));
  Check('від''ємний режим відхиляється', not BgApply(-1, False));
  Check('великий режим відхиляється', not BgApply(999, False));
end;

procedure TestLitDeterministic;
var
  A, B: Boolean;
  I: LongInt;
  Stable: Boolean;
begin
  { Той самий вхід мусить давати той самий результат — інакше кадр мерехтить. }
  Stable := True;
  for I := 0 to 40 do
  begin
    A := GalaxyLitAt(I, I * 3, 13);
    B := GalaxyLitAt(I, I * 3, 13);
    if A <> B then
      Stable := False;
  end;
  Check('освітленість детермінована', Stable);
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
    WriteLn('usage: vy_galaxy_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_galaxy: самотест');
  TestFogBounds;
  TestFogMonotonic;
  TestLumRange;
  TestLumCentre;
  TestBgApply;
  TestLitDeterministic;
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
