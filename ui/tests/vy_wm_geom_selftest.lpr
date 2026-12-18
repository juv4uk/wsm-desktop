{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm, геометр╕я: чи збер╕га╓ться те, що передали.

  Перший тест vy_wm перев╕ряв лише межу WinMax. Тут - що WmAdd
  справд╕ кладе X, Y, W, H, вид ╕ заголовок у в╕кно, що два в╕кна
  не плутають геометр╕ю й що задовгий заголовок не валить.

  Запуск: vy_wm_geom_selftest --selftest }

program vy_wm_geom_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm;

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

var
  Wm: TWm;
  i, A, B: LongInt;
  Long: string;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_wm_geom_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$E7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$D1' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$D7#$A6#$CB#$CE#$C1' ==');

  WmInit(Wm, 80, 30);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$C4#$CF#$C4#$C1#$CE#$CF'', WmAdd(Wm, 2, 3, 20, 10, 0, #$F4#$C5#$D3#$D4''));
  i := Wm.Count - 1;
  Check('X '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].X = 2, Format('%d', [Wm.Win[i].X]));
  Check('Y '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].Y = 3, Format('%d', [Wm.Win[i].Y]));
  Check('W '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].W = 20, Format('%d', [Wm.Win[i].W]));
  Check('H '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].H = 10, Format('%d', [Wm.Win[i].H]));
  Check(#$D7#$C9#$C4' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].Kind = 0, Format('%d', [Wm.Win[i].Kind]));
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[i].Title = #$F4#$C5#$D3#$D4'', Wm.Win[i].Title);

  WriteLn('== '#$E4#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C5' '#$D0#$CC#$D5#$D4#$C1#$C0#$D4#$D8#$D3#$D1' ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 1, 1, 10, 5, 0, #$D0#$C5#$D2#$DB#$C5'');
  WmAdd(Wm, 40, 20, 30, 8, 0, #$C4#$D2#$D5#$C7#$C5'');
  A := 0;
  B := 1;
  Check(#$D0#$C5#$D2#$DB#$C5' '#$DA#$C2#$C5#$D2#$C5#$C7#$CC#$CF' '#$D3#$D7#$CF#$C0' '#$C7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$C0'',
    (Wm.Win[A].X = 1) and (Wm.Win[A].W = 10) and (Wm.Win[A].Title = #$D0#$C5#$D2#$DB#$C5''));
  Check(#$C4#$D2#$D5#$C7#$C5' '#$DA#$C2#$C5#$D2#$C5#$C7#$CC#$CF' '#$D3#$D7#$CF#$C0' '#$C7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$C0'',
    (Wm.Win[B].X = 40) and (Wm.Win[B].W = 30) and (Wm.Win[B].Title = #$C4#$D2#$D5#$C7#$C5''));
  Check(#$CE#$CF#$CD#$C5#$D2#$C9' '#$D7#$A6#$CB#$CF#$CE' '#$D2#$A6#$DA#$CE#$A6'', Wm.Win[A].Id <> Wm.Win[B].Id,
    Format('%d '#$A6' %d', [Wm.Win[A].Id, Wm.Win[B].Id]));

  WriteLn('== '#$FA#$C1#$C4#$CF#$D7#$C7#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 400 do
    Long := Long + #$F1'';
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$C4#$CF#$D7#$C7#$C9#$CD' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$CF#$CD' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'',
    WmAdd(Wm, 0, 0, 10, 5, 0, Long));
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF', '#$C1' '#$CE#$C5' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$C2#$C1#$CA#$D4#$C1'',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== '#$E7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$D1' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$C5#$CB#$D2#$C1#$CE#$C1' ==');

  WmInit(Wm, 80, 30);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DB#$C9#$D2#$DB#$C5' '#$DA#$C1' '#$C5#$CB#$D2#$C1#$CE' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', WmAdd(Wm, 0, 0, 200, 100, 0, #$DB#$C9#$D2#$CF#$CB#$C5''));
  i := Wm.Count - 1;
  WriteLn('  ('#$A6#$CE#$C6#$CF') W=200 '#$CE#$C1' '#$C5#$CB#$D2#$C1#$CE#$A6' 80 -> W=', Wm.Win[i].W);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
