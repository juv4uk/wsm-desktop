{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка фону "галактика" (ui/src/vy_galaxy.pas).

  Модуль малю╓ ст╕л без картинок: яскрав╕сть точки виводиться з
  положення в галактиц╕, а видим╕сть - з р╕вня Z ╕ впорядкованого
  дизерингу Бай╓ра. Помилка тут не валить зб╕рку, вона просто тихо
  показу╓ неправильне небо.

  Перев╕ря╓мо те, що мусить триматись за будь-яких даних:

    - яскрав╕сть н╕коли не в╕д'╓мна й не б╕льша за стелю 1.6;
    - центр яскрав╕ший за далеч╕нь;
    - туман Z зроста╓ в╕д 0 до 1 ╕ не виходить за меж╕;
    - BgApply в╕дхиля╓ не╕снуючий режим ╕ не псу╓ стан;
    - GalaxyLitAt детерм╕нований ╕ не пада╓ на краях д╕апазону Z.
}

program vy_galaxy_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Math, vy_galaxy;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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
  Check('режим 0 прийма╓ться', BgApply(0, False));
  Check('п╕сля режиму 0 BgMode = 0', BgMode = 0, IntToStr(BgMode));
  Check('прапорець негативу скида╓ться', not BgNegative);

  Check('останн╕й режим прийма╓ться', BgApply(BgModeCount - 1, True));
  Check('прапорець негативу ставиться', BgNegative);

  Check('в╕д''╓мний режим в╕дхиля╓ться', not BgApply(-1, False));
  Check('режим за межею в╕дхиля╓ться', not BgApply(BgModeCount, False));
  Check('стан не з╕псовано п╕сля в╕дмови',
    (BgMode = BgModeCount - 1) and BgNegative,
    Format('%d / %s', [BgMode, BoolToStr(BgNegative, True)]));

  Bad := 0;
  for Mode := 0 to BgModeCount - 1 do
    if not BgApply(Mode, False) then
      Inc(Bad);
  Check('ус╕ оголошен╕ режими приймаються', Bad = 0, IntToStr(Bad));
end;

procedure TestFog;
var
  Z: LongInt;
  V, Prev: Double;
  Bad: LongInt;
begin
  Check('туман при Z=0 дор╕вню╓ 0', GalaxyFog(0) = 0.0);
  Check('туман при Z=6 дор╕вню╓ 0', GalaxyFog(6) = 0.0);
  Check('туман при Z=16 дор╕вню╓ 1', GalaxyFog(16) = 1.0);
  Check('туман при Z=21 дор╕вню╓ 1', GalaxyFog(21) = 1.0);
  Check('туман при Z=-5 не в╕д''╓мний', GalaxyFog(-5) >= 0.0);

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
  Check('туман не спада╓ ╕ трима╓ться 0..1', Bad = 0, IntToStr(Bad));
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
  Check('яскрав╕сть ск╕нченна всюди', NonFinite = 0, IntToStr(NonFinite));
  Check('яскрав╕сть трима╓ться 0..GalaxyLumMax', Bad = 0,
    Format('%d поза межами; %s', [Bad, Detail]));

  Center := GalaxyLum(0, 0);
  Far := GalaxyLum(100, 100);
  Check('центр яскрав╕ший за далеч╕нь', Center > Far,
    Format('%.4f проти %.4f', [Center, Far]));
  Check('центр додатний', Center > 0.0, Format('%.4f', [Center]));
  Check('далеч╕нь майже темна', Far < 0.05, Format('%.4f', [Far]));
  Check('яскрав╕сть детерм╕нована', GalaxyLum(3.5, -7.25) = GalaxyLum(3.5, -7.25));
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
  Check('видим╕сть детерм╕нована на всьому д╕апазон╕ Z', Bad = 0, IntToStr(Bad));
  Check('хоч щось та св╕титься', Lit > 0, IntToStr(Lit));
  Check('св╕титься не все п╕дряд', Lit < 17 * 17 * (ZoomMax + 1), IntToStr(Lit));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_galaxy: самоперев╕рка');
  TestBgApply;
  TestFog;
  TestLum;
  TestLitAt;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('WSM_GALAXY_SELFTEST_OK');
  Halt(0);
end.
