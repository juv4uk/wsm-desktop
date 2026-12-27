{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка фону "галактика" (ui/src/vy_galaxy.pas).

  Модуль малює стіл без картинок: яскравість точки виводиться з
  положення в галактиці, а видимість - з рівня Z і впорядкованого
  дизерингу Байєра. Помилка тут не валить збірку, вона просто тихо
  показує неправильне небо.

  Перевіряємо те, що мусить триматись за будь-яких даних:

    - яскравість ніколи не від'ємна й не більша за стелю 1.6;
    - центр яскравіший за далечінь;
    - туман Z зростає від 0 до 1 і не виходить за межі;
    - BgApply відхиляє неіснуючий режим і не псує стан;
    - GalaxyLitAt детермінований і не падає на краях діапазону Z.
}

program vy_galaxy_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Math, vy_galaxy;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestBgApply;
var
  Mode, Bad: LongInt;
begin
  Check('режим 0 приймається', BgApply(0, False), '');
  Check('після режиму 0 BgMode = 0', BgMode = 0, IntToStr(BgMode));
  Check('прапорець негативу скидається', not BgNegative, '');

  Check('останній режим приймається', BgApply(BgModeCount - 1, True), '');
  Check('прапорець негативу ставиться', BgNegative, '');

  Check('від''ємний режим відхиляється', not BgApply(-1, False), '');
  Check('режим за межею відхиляється', not BgApply(BgModeCount, False), '');
  Check('стан не зіпсовано після відмови',
    (BgMode = BgModeCount - 1) and BgNegative,
    Format('%d / %s', [BgMode, BoolToStr(BgNegative, True)]));

  Bad := 0;
  for Mode := 0 to BgModeCount - 1 do
    if not BgApply(Mode, False) then
      Inc(Bad);
  Check('усі оголошені режими приймаються', Bad = 0, IntToStr(Bad));
end;

procedure TestFog;
var
  Z: LongInt;
  V, Prev: Double;
  Bad: LongInt;
begin
  Check('туман при Z=0 дорівнює 0', GalaxyFog(0) = 0.0, '');
  Check('туман при Z=6 дорівнює 0', GalaxyFog(6) = 0.0, '');
  Check('туман при Z=16 дорівнює 1', GalaxyFog(16) = 1.0, '');
  Check('туман при Z=21 дорівнює 1', GalaxyFog(21) = 1.0, '');
  Check('туман при Z=-5 не від''ємний', GalaxyFog(-5) >= 0.0, '');

  Bad := 0;
  Prev := GalaxyFog(0);
  for Z := 1 to 24 do
  begin
    V := GalaxyFog(Z);
    if (V < 0.0) or (V > 1.0) then
      Inc(Bad);
    if V < Prev then
      Inc(Bad);
    Prev := V;
  end;
  Check('туман не спадає і тримається 0..1', Bad = 0, IntToStr(Bad));
end;

procedure TestLum;
var
  X, Y, Bad, NonFinite: LongInt;
  V, Center, Far: Double;
  Detail: string;
begin
  Bad := 0;
  NonFinite := 0;
  Detail := '';
  for Y := -40 to 40 do
    for X := -40 to 40 do
    begin
      V := GalaxyLum(X, Y);
      if IsNan(V) or IsInfinite(V) then
        Inc(NonFinite);
      if (V < 0.0) or (V > GalaxyLumMax) then
      begin
        Inc(Bad);
        if Detail = '' then
          Detail := Format('перша: (%d,%d) = %.9f', [X, Y, V]);
      end;
    end;
  Check('яскравість скінченна всюди', NonFinite = 0, IntToStr(NonFinite));
  Check('яскравість тримається 0..GalaxyLumMax', Bad = 0,
    Format('%d поза межами; %s', [Bad, Detail]));

  Center := GalaxyLum(0, 0);
  Far := GalaxyLum(100, 100);
  Check('центр яскравіший за далечінь', Center > Far,
    Format('%.4f проти %.4f', [Center, Far]));
  Check('центр додатний', Center > 0.0, Format('%.4f', [Center]));
  Check('далечінь майже темна', Far < 0.05, Format('%.4f', [Far]));
  Check('яскравість детермінована', GalaxyLum(3.5, -7.25) = GalaxyLum(3.5, -7.25), '');
end;

procedure TestLitAt;
var
  Z, Bad, Lit: LongInt;
  X, Y: LongInt;
  A, B: Boolean;
begin
  Bad := 0;
  Lit := 0;
  for Z := 0 to ZoomMax do
    for Y := -8 to 8 do
      for X := -8 to 8 do
      begin
        A := GalaxyLitAt(X, Y, Z);
        B := GalaxyLitAt(X, Y, Z);
        if A <> B then
          Inc(Bad);
        if A then
          Inc(Lit);
      end;
  Check('видимість детермінована на всьому діапазоні Z', Bad = 0, IntToStr(Bad));
  Check('хоч щось та світиться', Lit > 0, IntToStr(Lit));
  Check('світиться не все підряд', Lit < 17 * 17 * (ZoomMax + 1), IntToStr(Lit));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('vy_galaxy: самоперевірка');
  TestBgApply;
  TestFog;
  TestLum;
  TestLitAt;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('WSM_GALAXY_SELFTEST_OK');
  Halt(0);
end.
