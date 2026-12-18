{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: межа в╕кон, нульов╕ розм╕ри, порожн╕й менеджер.

  Менеджер в╕кон не мав перев╕рок. Покрито м╕стк╕сть WinMax,
  повед╕нку при переповненн╕, вироджену геометр╕ю й те, що
  заголовок збер╕га╓ться.

  Запуск: vy_wm_selftest --selftest }

program vy_wm_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm;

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
  Damage: TRegion;
  i, Added: LongInt;
  Ok: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_wm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CD#$C5#$CE#$C5#$C4#$D6#$C5#$D2' ==');

  WmInit(Wm, 80, 30);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$A7' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5#$CD#$C1#$A4'', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== '#$E4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' ==');

  WmInit(Wm, 80, 30);
  Check(#$D0#$C5#$D2#$DB#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', WmAdd(Wm, 1, 1, 20, 10, 0, #$F4#$C5#$D3#$D4''));
  Check(#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$D3#$D4#$C1#$D7#$D3#$D1' 1', Wm.Count = 1, Format('%d', [Wm.Count]));
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Wm.Win[Wm.Count - 1].Title = #$F4#$C5#$D3#$D4'',
    Wm.Win[Wm.Count - 1].Title);

  WriteLn('== '#$ED#$C5#$D6#$C1' WinMax ==');

  WmInit(Wm, 80, 30);
  Added := 0;
  for i := 1 to WinMax + 8 do
    if WmAdd(Wm, 0, 0, 10, 5, 0, #$F7'' + IntToStr(i)) then
      Inc(Added);
  Check(#$C4#$CF#$C4#$C1#$CE#$CF' '#$D2#$A6#$D7#$CE#$CF' WinMax '#$D7#$A6#$CB#$CF#$CE'', Added = WinMax,
    Format('%d '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' %d', [Added, WinMax]));
  Check(#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' WinMax', Wm.Count <= WinMax,
    Format('%d', [Wm.Count]));
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'',
    not WmAdd(Wm, 0, 0, 10, 5, 0, #$DA#$C1#$CA#$D7#$C5''));

  WriteLn('== '#$F7#$C9#$D2#$CF#$C4#$D6#$C5#$CE#$C1' '#$C7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$D1' ==');

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, 0, 0, 0, 0, 0, #$CE#$D5#$CC#$D8'');
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  WriteLn('  ('#$A6#$CE#$C6#$CF') WmAdd(0,0,0,0) = ', Ok);

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, -5, -5, 10, 5, 0, #$CD#$A6#$CE#$D5#$D3'');
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  WriteLn('  ('#$A6#$CE#$C6#$CF') WmAdd(-5,-5,10,5) = ', Ok);

  WriteLn('== '#$F0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, #$C1'');
  WmInit(Wm, 40, 20);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$CF#$DE#$C9#$DD#$C1#$A4' '#$D7#$A6#$CB#$CE#$C1'', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  { Порожн╕й Диспетчер завдань ма╓ пояснити, що в╕кон нема╓, а не
    показувати порожню рамку. Заглушка не ╓ в╕кном: TaskCount = 0,
    тож "Закрити в╕кно" на н╕й н╕чого не робить. }
  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8' ==');
  WmTaskOpen(Wm, Damage);
  Check(#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5#$CD#$C1#$A4'', Wm.TaskCount = 0, '');
  Check(#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D0#$CF#$D1#$D3#$CE#$C0#$D7#$C1#$CC#$D8#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'',
    Wm.TaskDlg.Ctl[0].ItemCount = 1, '');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
