{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_frame: п╕ксел╕, меж╕ кадру, клонування.

  Модуль кадру не мав перев╕рок. Покрито читання й запис п╕кселя,
  виходи за меж╕, в╕д'╓мн╕ координати, порожн╕й кадр ╕ те, що
  клон не под╕ля╓ пам'ять з ориг╕налом.

  Запуск: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame;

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
  F, G: TFrame;
  B: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_frame_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F2#$CF#$DA#$CD#$A6#$D2#$C9' ==');

  FrameInit(F, 80, 30);
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1'', FrameW(F) = 80, Format('%d', [FrameW(F)]));
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1'', FrameH(F) = 30, Format('%d', [FrameH(F)]));

  WriteLn('== '#$F0#$A6#$CB#$D3#$C5#$CC#$A6' ==');

  FrameInit(F, 80, 30);
  FrameSet(F, 5, 7, True);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$A6' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'', FrameGet(F, 5, 7));
  FrameSet(F, 5, 7, False);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$DE#$CF#$D2#$CE#$CF#$C7#$CF' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$DE#$CF#$D2#$CE#$C5'', not FrameGet(F, 5, 7));

  WriteLn('== '#$ED#$C5#$D6#$A6' ==');

  FrameInit(F, 80, 30);
  Check('X '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, 80, 0));
  Check('Y '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, 0, 30));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' X '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, -1, 0));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' Y '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, 0, -1));
  FrameSet(F, 79, 29, True);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'', FrameGet(F, 79, 29));

  FrameSet(F, 80, 0, True);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 0, 30, True);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2' ==');

  FrameInit(F, 0, 0);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$CB#$C1#$C4#$D2' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA' '#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$C7#$CF' '#$CB#$C1#$C4#$D2#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FrameGet(F, 0, 0));

  WriteLn('== '#$EB#$CC#$CF#$CE' ==');

  FrameInit(F, 20, 10);
  FrameSet(F, 3, 3, True);
  FrameClone(F, G);
  Check(#$CB#$CC#$CF#$CE' '#$CD#$C1#$A4' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$DB#$C9#$D2#$C9#$CE#$D5'', FrameW(G) = 20);
  Check(#$CB#$CC#$CF#$CE' '#$CD#$C1#$A4' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$D7#$C9#$D3#$CF#$D4#$D5'', FrameH(G) = 10);
  Check(#$CB#$CC#$CF#$CE' '#$D7#$A6#$C4#$D4#$D7#$CF#$D2#$C0#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8'', FrameGet(G, 3, 3));

  FrameSet(G, 3, 3, False);
  Check(#$DA#$CD#$A6#$CE#$C1' '#$CB#$CC#$CF#$CE#$C1' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$C9#$CC#$C1' '#$CF#$D2#$C9#$C7#$A6#$CE#$C1#$CC'', FrameGet(F, 3, 3),
    #$CF#$D2#$C9#$C7#$A6#$CE#$C1#$CC' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1' '#$D2#$C1#$DA#$CF#$CD' '#$DA' '#$CB#$CC#$CF#$CE#$CF#$CD'');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
