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

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_galaxy;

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
  V, Prev: LongInt;
  Bad: LongInt;
begin
  Check('туман при Z=0 дорівнює 0', GalaxyFog(0) = 0, '');
  Check('туман при Z=6 дорівнює 0', GalaxyFog(6) = 0, '');
  Check('туман при Z=16 дорівнює Q16', GalaxyFog(16) = GalaxyCoordOne, '');
  Check('туман при Z=21 дорівнює Q16', GalaxyFog(21) = GalaxyCoordOne, '');
  Check('туман при Z=-5 не від''ємний', GalaxyFog(-5) >= 0, '');

  Bad := 0;
  Prev := GalaxyFog(0);
  for Z := 1 to 24 do
  begin
    V := GalaxyFog(Z);
    if (V < 0) or (V > GalaxyCoordOne) then
      Inc(Bad);
    if V < Prev then
      Inc(Bad);
    Prev := V;
  end;
  Check('туман не спадає і тримається 0..Q16', Bad = 0, IntToStr(Bad));
end;

procedure TestLum;
var
  X, Y, Bad: LongInt;
  V, Center, Far: LongInt;
begin
  Bad := 0;
  for Y := -40 to 40 do
    for X := -40 to 40 do
    begin
      V := GalaxyLum(Int64(X) * GalaxyCoordOne,
        Int64(Y) * GalaxyCoordOne);
      if (V < 0) or (V > GalaxyLumMax) then
        Inc(Bad);
    end;
  Check('яскравість є цілим значенням у межах 0..GalaxyLumMax',
    Bad = 0, IntToStr(Bad));

  Center := GalaxyLum(0, 0);
  Far := GalaxyLum(100 * GalaxyCoordOne, 100 * GalaxyCoordOne);
  Check('центр яскравіший за далечінь', Center > Far,
    Format('%d проти %d', [Center, Far]));
  Check('центр додатний', Center > 0, IntToStr(Center));
  Check('далечінь майже темна', Far < 50, IntToStr(Far));
  Check('яскравість детермінована',
    GalaxyLum(3 * GalaxyCoordOne + GalaxyCoordOne div 2,
      -7 * GalaxyCoordOne - GalaxyCoordOne div 4) =
    GalaxyLum(3 * GalaxyCoordOne + GalaxyCoordOne div 2,
      -7 * GalaxyCoordOne - GalaxyCoordOne div 4), '');
end;

procedure TestBayer;
const
  Expected: array[0..7, 0..7] of Byte = (
    (0, 32, 8, 40, 2, 34, 10, 42),
    (48, 16, 56, 24, 50, 18, 58, 26),
    (12, 44, 4, 36, 14, 46, 6, 38),
    (60, 28, 52, 20, 62, 30, 54, 22),
    (3, 35, 11, 43, 1, 33, 9, 41),
    (51, 19, 59, 27, 49, 17, 57, 25),
    (15, 47, 7, 39, 13, 45, 5, 37),
    (63, 31, 55, 23, 61, 29, 53, 21));
var
  X, Y, Value, Bad: LongInt;
  Seen: QWord;
begin
  Bad := 0;
  Seen := 0;
  for Y := 0 to 7 do
    for X := 0 to 7 do
    begin
      Value := GalaxyBayerLevel(X, Y);
      if (Value < 0) or (Value > 63) then
        Inc(Bad)
      else
      begin
        if (Seen and (QWord(1) shl Value)) <> 0 then
          Inc(Bad);
        Seen := Seen or (QWord(1) shl Value);
      end;
      if Value <> Expected[Y, X] then
        Inc(Bad);
      if (GalaxyBayerLevel(X + 8, Y) <> Value) or
         (GalaxyBayerLevel(X, Y + 8) <> Value) then
        Inc(Bad);
    end;
  if Seen <> High(QWord) then
    Inc(Bad);
  Check('Bayer 8x8: точна стара матриця, 64 різні рівні та період 8',
    Bad = 0, IntToStr(Bad));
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
  TestBayer;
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
