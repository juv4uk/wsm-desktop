{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_replay: хибн╕ рядки, порожн╕й вх╕д, збереження стану.

  Модуль мав 53 рядки й жодно╖ перев╕рки. Тест зосереджений на тому,
  що можна довести без фреймбуфера: розб╕р рядка, в╕дмова на хиби,
  незм╕нн╕сть покажчика при помилц╕.

  Запуск: vy_replay_selftest --selftest }

program vy_replay_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm, vy_frame, vy_replay;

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
  F: TFrame;
  PX, PY: LongInt;
  Err: string;
  Long: string;
  i: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_replay_selftest --selftest');
    Halt(2);
  end;

  WmInit(Wm, 80, 30);
  FrameInit(F, 80, 30);
  PX := 10;
  PY := 20;

  WriteLn('== '#$E8#$C9#$C2#$CE#$A6' '#$D7#$C8#$CF#$C4#$C9' ==');

  Err := ReplayLine(Wm, F, PX, PY, '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1'', Err = '', Err);

  Err := ReplayLine(Wm, F, PX, PY, '   ');
  Check(#$D2#$D1#$C4#$CF#$CB' '#$A6#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1'', Err = '', Err);

  Err := ReplayLine(Wm, F, PX, PY, #$E3#$E5' '#$EE#$E5' '#$EB#$EF#$ED#$E1#$EE#$E4#$E1'');
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := ReplayLine(Wm, F, PX, PY, 'Q');
  Check(#$CF#$C4#$CE#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := ReplayLine(Wm, F, PX, PY, 'M');
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C2#$C5#$DA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  WriteLn('== '#$F0#$CF#$CB#$C1#$D6#$DE#$C9#$CB' '#$D0#$D2#$C9' '#$D0#$CF#$CD#$C9#$CC#$C3#$A6' ==');

  PX := 10;
  PY := 20;
  Err := ReplayLine(Wm, F, PX, PY, #$D3#$CD#$A6#$D4#$D4#$D1'');
  Check(#$D0#$CF#$CB#$C1#$D6#$DE#$C9#$CB' X '#$CE#$C5' '#$DA#$D3#$D5#$CE#$D5#$D7#$D3#$D1' '#$D0#$D2#$C9' '#$D0#$CF#$CD#$C9#$CC#$C3#$A6'', PX = 10, Format('X=%d', [PX]));
  Check(#$D0#$CF#$CB#$C1#$D6#$DE#$C9#$CB' Y '#$CE#$C5' '#$DA#$D3#$D5#$CE#$D5#$D7#$D3#$D1' '#$D0#$D2#$C9' '#$D0#$CF#$CD#$C9#$CC#$C3#$A6'', PY = 20, Format('Y=%d', [PY]));

  WriteLn('== '#$E4#$CF#$D7#$C7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' ==');

  SetLength(Long, 0);
  for i := 1 to 4000 do
    Long := Long + 'Z';
  Err := ReplayLine(Wm, F, PX, PY, Long);
  Check(#$C4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$C4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  WriteLn('== '#$F0#$CF#$D7#$D4#$CF#$D2#$CE#$A6' '#$D7#$C9#$CB#$CC#$C9#$CB#$C9' ==');

  PX := 0;
  PY := 0;
  Err := ReplayLine(Wm, F, PX, PY, #$D3#$CD#$A6#$D4#$D4#$D1'');
  Err := ReplayLine(Wm, F, PX, PY, #$D3#$CD#$A6#$D4#$D4#$D1'');
  Check(#$C4#$D7#$C1' '#$C8#$C9#$C2#$CE#$A6' '#$D7#$C9#$CB#$CC#$C9#$CB#$C9' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$D3#$D4#$C1#$CE' '#$D0#$A6#$D3#$CC#$D1' '#$C4#$D7#$CF#$C8' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB' '#$CE#$C5#$DA#$CD#$A6#$CE#$CE#$C9#$CA'', (PX = 0) and (PY = 0));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
