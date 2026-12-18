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

{$mode objfpc}{$H+}{$codepage UTF8}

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
  Check(#$D2#$C5#$D6#$C9#$CD' 0 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', BgApply(0, False));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D2#$C5#$D6#$C9#$CD#$D5' 0 BgMode = 0', BgMode = 0, IntToStr(BgMode));
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$CE#$C5#$C7#$C1#$D4#$C9#$D7#$D5' '#$D3#$CB#$C9#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', not BgNegative);

  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', BgApply(BgModeCount - 1, True));
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$CE#$C5#$C7#$C1#$D4#$C9#$D7#$D5' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8#$D3#$D1'', BgNegative);

  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BgApply(-1, False));
  Check(#$D2#$C5#$D6#$C9#$CD' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BgApply(BgModeCount, False));
  Check(#$D3#$D4#$C1#$CE' '#$CE#$C5' '#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$CF' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9'',
    (BgMode = BgModeCount - 1) and BgNegative,
    Format('%d / %s', [BgMode, BoolToStr(BgNegative, True)]));

  Bad := 0;
  for Mode := 0 to BgModeCount - 1 do
    if not BgApply(Mode, False) then
      Inc(Bad);
  Check(#$D5#$D3#$A6' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$A6' '#$D2#$C5#$D6#$C9#$CD#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'', Bad = 0, IntToStr(Bad));
end;

procedure TestFog;
var
  Z: LongInt;
  V, Prev: Double;
  Bad: LongInt;
begin
  Check(#$D4#$D5#$CD#$C1#$CE' '#$D0#$D2#$C9' Z=0 '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 0', GalaxyFog(0) = 0.0);
  Check(#$D4#$D5#$CD#$C1#$CE' '#$D0#$D2#$C9' Z=6 '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 0', GalaxyFog(6) = 0.0);
  Check(#$D4#$D5#$CD#$C1#$CE' '#$D0#$D2#$C9' Z=16 '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 1', GalaxyFog(16) = 1.0);
  Check(#$D4#$D5#$CD#$C1#$CE' '#$D0#$D2#$C9' Z=21 '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' 1', GalaxyFog(21) = 1.0);
  Check(#$D4#$D5#$CD#$C1#$CE' '#$D0#$D2#$C9' Z=-5 '#$CE#$C5' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA'', GalaxyFog(-5) >= 0.0);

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
  Check(#$D4#$D5#$CD#$C1#$CE' '#$CE#$C5' '#$D3#$D0#$C1#$C4#$C1#$A4' '#$A6' '#$D4#$D2#$C9#$CD#$C1#$A4#$D4#$D8#$D3#$D1' 0..1', Bad = 0, IntToStr(Bad));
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
          Detail := Format(#$D0#$C5#$D2#$DB#$C1': (%d,%d) = %.9f', [X, Y, V]);
      end;
    end;
  Check(#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$D3#$D4#$D8' '#$D3#$CB#$A6#$CE#$DE#$C5#$CE#$CE#$C1' '#$D7#$D3#$C0#$C4#$C9'', NonFinite = 0, IntToStr(NonFinite));
  Check(#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$D3#$D4#$D8' '#$D4#$D2#$C9#$CD#$C1#$A4#$D4#$D8#$D3#$D1' 0..GalaxyLumMax', Bad = 0,
    Format('%d '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'; %s', [Bad, Detail]));

  Center := GalaxyLum(0, 0);
  Far := GalaxyLum(100, 100);
  Check(#$C3#$C5#$CE#$D4#$D2' '#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$DB#$C9#$CA' '#$DA#$C1' '#$C4#$C1#$CC#$C5#$DE#$A6#$CE#$D8'', Center > Far,
    Format('%.4f '#$D0#$D2#$CF#$D4#$C9' %.4f', [Center, Far]));
  Check(#$C3#$C5#$CE#$D4#$D2' '#$C4#$CF#$C4#$C1#$D4#$CE#$C9#$CA'', Center > 0.0, Format('%.4f', [Center]));
  Check(#$C4#$C1#$CC#$C5#$DE#$A6#$CE#$D8' '#$CD#$C1#$CA#$D6#$C5' '#$D4#$C5#$CD#$CE#$C1'', Far < 0.05, Format('%.4f', [Far]));
  Check(#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$D3#$D4#$D8' '#$C4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$C1'', GalaxyLum(3.5, -7.25) = GalaxyLum(3.5, -7.25));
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
  Check(#$D7#$C9#$C4#$C9#$CD#$A6#$D3#$D4#$D8' '#$C4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$C1' '#$CE#$C1' '#$D7#$D3#$D8#$CF#$CD#$D5' '#$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE#$A6' Z', Bad = 0, IntToStr(Bad));
  Check(#$C8#$CF#$DE' '#$DD#$CF#$D3#$D8' '#$D4#$C1' '#$D3#$D7#$A6#$D4#$C9#$D4#$D8#$D3#$D1'', Lit > 0, IntToStr(Lit));
  Check(#$D3#$D7#$A6#$D4#$C9#$D4#$D8#$D3#$D1' '#$CE#$C5' '#$D7#$D3#$C5' '#$D0#$A6#$C4#$D2#$D1#$C4'', Lit < 17 * 17 * (ZoomMax + 1), IntToStr(Lit));
end;

begin
  WriteLn('vy_galaxy: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestBgApply;
  TestFog;
  TestLum;
  TestLitAt;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn('WSM_GALAXY_SELFTEST_OK');
  Halt(0);
end.
