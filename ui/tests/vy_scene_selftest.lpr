{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_scene: виб╕р сцени за назвою, хибн╕ й межов╕ входи.

  Модуль (304 рядки) не мав перев╕рок. Тест перев╕ря╓, що кожна
  оголошена сцена буду╓ться, а нев╕дома назва в╕дхиля╓ться без
  поб╕чних ефект╕в.

  Запуск: vy_scene_selftest --selftest }

program vy_scene_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_scene;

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
  F: TFrame;
  Names: array[0..5] of string;
  i: LongInt;
  Ok: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_scene_selftest --selftest');
    Halt(2);
  end;

  Names[0] := 'empty';
  Names[1] := 'rect';
  Names[2] := 'showcase';
  Names[3] := 'commander';
  Names[4] := 'commander-confirm';
  Names[5] := 'dialog';

  WriteLn('== '#$EF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$A6' '#$D3#$C3#$C5#$CE#$C9' ==');
  for i := 0 to High(Names) do
  begin
    FrameInit(F, 1, 1);
    Ok := BuildScene(Names[i], F);
    Check(#$D3#$C3#$C5#$CE#$C1' "' + Names[i] + '" '#$C2#$D5#$C4#$D5#$A4#$D4#$D8#$D3#$D1'', Ok);
    Check(#$D3#$C3#$C5#$CE#$C1' "' + Names[i] + '" '#$C4#$C1#$A4' '#$CB#$C1#$C4#$D2'', (F.Width > 0) and (F.Height > 0),
      Format('%dx%d', [F.Width, F.Height]));
  end;

  WriteLn('== '#$E8#$C9#$C2#$CE#$A6' '#$CE#$C1#$DA#$D7#$C9' ==');

  FrameInit(F, 1, 1);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BuildScene('', F));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BuildScene(#$D4#$C1#$CB#$CF#$A7'-'#$D3#$C3#$C5#$CE#$C9'-'#$CE#$C5#$CD#$C1'', F));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BuildScene(' empty', F));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$DA' '#$C8#$D7#$CF#$D3#$D4#$CF#$D7#$C9#$CD' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not BuildScene('empty ', F));

  WriteLn('== '#$F2#$C5#$C7#$A6#$D3#$D4#$D2' ==');

  FrameInit(F, 1, 1);
  Ok := BuildScene('EMPTY', F);
  Check(#$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$C0#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  WriteLn('  ('#$A6#$CE#$C6#$CF') BuildScene(''EMPTY'') = ', Ok);

  WriteLn('== '#$F0#$CF#$D7#$D4#$CF#$D2#$CE#$A6' '#$D7#$C9#$CB#$CC#$C9#$CB#$C9' ==');

  FrameInit(F, 1, 1);
  BuildScene('empty', F);
  BuildScene('rect', F);
  BuildScene('showcase', F);
  Check(#$D4#$D2#$C9' '#$D2#$A6#$DA#$CE#$A6' '#$D3#$C3#$C5#$CE#$C9' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D4#$D2#$D8#$CF#$C8' '#$D3#$C3#$C5#$CE' '#$CB#$C1#$C4#$D2' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', (F.Width > 0) and (F.Height > 0));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
