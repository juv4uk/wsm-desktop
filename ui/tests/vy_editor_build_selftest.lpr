{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ╤нтеграц╕йний самотест FPC: процес не блоку╓ UI, вив╕д парситься, процес скасову╓ться. }
program vy_editor_build_selftest;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Root, SourcePath, FakeCompiler, SlowCompiler, HelloPath, FakeKistochka: string;
  B: PEditBuf;
  WinIndex, GridRows, DiagRow: LongInt;
  StartedAt: QWord;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failed); WriteLn('FAIL ', Name); end;
end;

procedure WriteExecutable(const Path, Body: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Body <> '' then F.WriteBuffer(Body[1], Length(Body));
  finally
    F.Free;
  end;
  if fpChmod(PChar(Path), &755) <> 0 then
    raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$D2#$CF#$C2#$C9#$D4#$C9' '#$D4#$C5#$D3#$D4#$CF#$D7#$C9#$CA' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$CE#$C9#$CD'');
end;

{ Крутить цикл UI, доки йде збирання чи запущена програма. }
procedure PumpUntilIdle(TimeoutMs: QWord);
var
  Quiet: LongInt;
begin
  StartedAt := GetTickCount64;
  Quiet := 0;
  while (Quiet < 3) and (GetTickCount64 - StartedAt < TimeoutMs) do
  begin
    EditorPump(Wm, Damage);
    if EditorBuildIsBusy or EditorRunIsBusy then Quiet := 0 else Inc(Quiet);
    Sleep(10);
  end;
end;

procedure PumpUntilFinished(TimeoutMs: QWord);
begin
  StartedAt := GetTickCount64;
  while EditorBuildIsBusy and (GetTickCount64 - StartedAt < TimeoutMs) do
  begin
    EditorPump(Wm, Damage);
    Sleep(10);
  end;
  EditorPump(Wm, Damage);
end;

begin
  Checks := 0;
  Failed := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-editor-build-' + IntToStr(GetTickCount64);
  if not ForceDirectories(Root) then
    raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$D5' '#$D4#$C5#$CB#$D5'');

  SourcePath := IncludeTrailingPathDelimiter(Root) + #$F0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD'.pas';
  FakeCompiler := IncludeTrailingPathDelimiter(Root) + 'fake-fpc.sh';
  SlowCompiler := IncludeTrailingPathDelimiter(Root) + 'slow-fpc.sh';
  WriteExecutable(FakeCompiler,
    '#!/bin/sh'#10 +
    'src=""'#10 +
    'for arg in "$@"; do src="$arg"; done'#10 +
    'printf "%s\n" "${src}(5,7) Error: '#$DB#$D4#$D5#$DE#$CE#$C1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'"'#10 +
    'sleep 1'#10 +
    'exit 1'#10);
  WriteExecutable(SlowCompiler, '#!/bin/sh'#10'exec /bin/sleep 30'#10);

  WmInit(Wm, 640, 480);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorHostSetCompilerPath(FakeCompiler);
  EditorOpenMemory(Wm, SourcePath,
    'program Demo;'#10'begin'#10'  WriteLn(42);'#10'  WriteLn(7);'#10'  WriteLn(13);'#10'end.', Damage);
  B := EditorBuffer;
  Check(B <> nil, #$C2#$D5#$C6#$C5#$D2' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
  Check(EditSaveFile(SourcePath, B^) = '', #$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' Pascal-'#$C6#$C1#$CA#$CC' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$CA'');
  Check(EditorHandleKey(Wm, Ord('x'), 0, Damage), #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$DA#$CD#$A6#$CE#$D5' '#$D0#$C5#$D2#$C5#$C4' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1#$CD'');
  Check(EditModified(B^), #$D0#$C5#$D2#$C5#$C4' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1#$CD' '#$A4' '#$CE#$C5#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1' '#$DA#$CD#$A6#$CE#$C1'');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'FPC '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C1#$D3#$C9#$CE#$C8#$D2#$CF#$CE#$CE#$CF', '#$C3#$C9#$CB#$CC' UI '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1'');
  PumpUntilFinished(4000);
  Check(not EditorBuildIsBusy, #$D0#$A6#$C4#$D3#$D4#$C1#$D7#$CE#$C9#$CA' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2' '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$CE#$CE#$D1' UI');
  Check(EditorDiagnosticCount = 1, 'stdout/stderr FPC '#$D0#$C5#$D2#$C5#$D4#$D7#$CF#$D2#$C5#$CE#$CF' '#$CE#$C1' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$D5'');
  Check(not EditModified(B^), #$DA#$CD#$A6#$CE#$C9' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF' '#$C4#$CF' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2#$C1'');

  WinIndex := ActiveTop(Wm);
  GridRows := Wm.Win[WinIndex].Grid^.Rows;
  DiagRow := GridRows - 6; { п'ятий рядок панел╕ д╕агностик почина╓ться тут }
  EditorMouseDown(Wm, Wm.Win[WinIndex].X + 4,
    Wm.Win[WinIndex].Y + TitleH + DiagRow * CellH + 1, Damage);
  Check((B^.Cursor.Line = 4) and (EditColumn(B^, B^.Cursor) = 6),
    #$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$C0' '#$D7#$C5#$C4#$C5' '#$CE#$C1' '#$D2#$D1#$C4#$CF#$CB' 5, '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' 7');

  EditorHostSetCompilerPath(SlowCompiler);
  Check(EditorHandleKey(Wm, Ord('y'), 0, Damage), #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$DA#$CD#$A6#$CE#$D5' '#$D0#$C5#$D2#$C5#$C4' '#$D7#$A6#$C4#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CD' F9');
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  EditorPump(Wm, Damage);
  Check((not EditorBuildIsBusy) and (EditorDiagnosticCount = 1),
    #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$C4#$CF' '#$D3#$D4#$C1#$D2#$D4#$D5' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$DA#$C1#$D0#$C9#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$C1#$D7#$D4#$CF#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1'');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, #$D4#$D2#$C9#$D7#$C1#$CC#$C9#$CA' '#$D4#$C5#$D3#$D4#$CF#$D7#$C9#$CA' '#$D0#$D2#$CF#$C3#$C5#$D3' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF'');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  Check(not EditorBuildIsBusy, #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4' '#$D0#$D2#$CF#$C3#$C5#$D3' '#$C2#$C5#$DA' '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$CE#$D1' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$C3#$A6#$A7'');

  { Справжн╕й FPC: в╕дкрив, зм╕нив, з╕брав ╕ запустив. }
  EditorHostSetCompilerPath('');
  HelloPath := IncludeTrailingPathDelimiter(Root) + #$D7#$A6#$D4#$C1#$CE#$CE#$D1'.pas';
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn('''#$D2#$C1#$DA''');'#10'  WriteLn(6 * 7);'#10'  Halt(3);'#10'end.', Damage);
  B := EditorBuffer;
  Check(EditSaveFile(HelloPath, B^) = '', #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1'');
  Check(WmAppKeyCommand(Wm, ActiveApp(Wm), kF1 + 8, modCtrl) = EditorCmdRun - CmdAppBase,
    'Ctrl+F9 '#$D5' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$A6' '#$C3#$C5' "'#$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'"');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check(EditorRunOutputCount = 2, #$D7#$C9#$D7#$A6#$C4' '#$DA#$A6#$C2#$D2#$C1#$CE#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D5' '#$D7#$A6#$CB#$CE#$A6'');
  Check((EditorRunOutputText(0) = #$D2#$C1#$DA'') and (EditorRunOutputText(1) = '42'),
    #$D2#$D1#$C4#$CB#$C9' '#$D7#$C9#$D7#$CF#$C4#$D5' '#$D4#$A6' '#$D3#$C1#$CD#$A6', '#$DD#$CF' '#$CE#$C1#$C4#$D2#$D5#$CB#$D5#$D7#$C1#$CC#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'');
  Check(not FileExists(ChangeFileExt(HelloPath, '.o')), #$D4#$C5#$CB#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CE#$C5' '#$DA#$C1#$D3#$CD#$A6#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');

  { Зм╕нив ╕ запустив знову: працю╓ вже нова програма. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn('''#$C4#$D7#$C1''');'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$DA#$CD#$A6#$CE#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorRunOutputCount = 1) and (EditorRunOutputText(0) = #$C4#$D7#$C1''), #$D0#$A6#$D3#$CC#$D1' '#$DA#$CD#$A6#$CE#$C9' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF' '#$CE#$CF#$D7#$D5' '#$D7#$C5#$D2#$D3#$A6#$C0'');

  { Помилка в код╕: н╕чого не запуска╓ться, ╓ д╕агностика. }
  EditorOpenMemory(Wm, HelloPath, 'program Hello;'#10'begin'#10'  '#$C3#$C5#$EE#$C5'Pascal'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorDiagnosticCount > 0) and (not EditorRunIsBusy), #$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$C0' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$C3#$A6#$A7' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$CE#$C5#$CD#$C1'');

  { Програму, що не завершу╓ться, можна зупинити. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  while True do ;'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$C2#$C5#$DA#$CB#$A6#$CE#$C5#$DE#$CE#$C9#$CA' '#$C3#$C9#$CB#$CC' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
  EditorCommand(Wm, EditorCmdRun, Damage);
  StartedAt := GetTickCount64;
  while (not EditorRunIsBusy) and (GetTickCount64 - StartedAt < 60000) do
  begin
    EditorPump(Wm, Damage);
    Sleep(10);
  end;
  Check(EditorRunIsBusy, #$C4#$CF#$D7#$C7#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D0#$D2#$C1#$C3#$C0#$A4', '#$C3#$C9#$CB#$CC' UI '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1'');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilIdle(5000);
  Check(not EditorRunIsBusy, '"'#$FA#$D5#$D0#$C9#$CE#$C9#$D4#$C9'" '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'');

  { К╕сточка: той самий конве╓р, ╕нший збирач. П╕дставний kistochka перев╕ря╓
    прапорц╕ й в╕дда╓ д╕агностику у формат╕ FPC. }
  FakeKistochka := IncludeTrailingPathDelimiter(Root) + 'fake-kistochka.sh';
  WriteExecutable(FakeKistochka,
    '#!/bin/sh'#10 +
    'src=""; diag=no; out=no'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in --diag) diag=yes;; -o) out=yes;; esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'if [ $diag = yes ] && [ $out = yes ]; then'#10 +
    '  printf "%s\n" "${src}(3,4) Error: '#$D0#$A6#$C4#$D3#$D4#$C1#$D7#$CE#$C1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9'"'#10 +
    'else'#10 +
    '  printf "%s\n" "${src}(1,1) Error: '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$D5' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF' '#$C2#$C5#$DA' --diag '#$C1#$C2#$CF' -o"'#10 +
    'fi'#10 +
    'exit 1'#10);
  EditorHostSetKistochkaPath(FakeKistochka);
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$D4#$C5#$CB#$D3#$D4' '#$C4#$CC#$D1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
  EditorCommand(Wm, EditorCmdBuildK, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and EditorBuildUsesKistochka, #$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$CF#$C0' '#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF', '#$C1' '#$CE#$C5' FPC');
  PumpUntilFinished(4000);
  Check(EditorDiagnosticCount = 1, #$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9' '#$D0#$CF#$D4#$D2#$C1#$D0#$C9#$CC#$C1' '#$D7' '#$D3#$D0#$A6#$CC#$D8#$CE#$D5' '#$D0#$C1#$CE#$C5#$CC#$D8'');
  EditorHostSetKistochkaPath('');
  DeleteFile(FakeKistochka);

  { Справжня К╕сточка, якщо ╖╖ збудовано в дерев╕: збира╓ й запуска╓. }
  if FileExists('tools/pascal/kistochka/kistochka') then
  begin
    EditorHostSetKistochkaPath(ExpandFileName('tools/pascal/kistochka/kistochka'));
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$C4#$CC#$D1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D8#$CF#$A7' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
    EditorCommand(Wm, EditorCmdRunK, Damage);
    PumpUntilIdle(30000);
    WriteLn(#$F3#$D4#$C1#$D4#$D5#$D3' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5': ', EditorStatusText);
    Check((EditorDiagnosticCount = 0) and (not EditorRunIsBusy) and
      (Pos('5', EditorStatusText) > 0), #$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C1' '#$DA#$A6#$C2#$D2#$C1#$CC#$C1' '#$CA' '#$DA#$C1#$D0#$D5#$D3#$D4#$C9#$CC#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'');
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  X := 1;'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', #$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
    EditorCommand(Wm, EditorCmdBuildK, Damage);
    PumpUntilIdle(30000);
    Check(EditorDiagnosticCount = 1, #$D0#$CF#$CD#$C9#$CC#$CB#$D5' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$CF#$C0' '#$D2#$D1#$C4#$CB#$C1'');
    EditorHostSetKistochkaPath('');
  end;

  { Звичайне "З╕брати" знову вжива╓ FPC. }
  EditorHostSetCompilerPath(SlowCompiler);
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and (not EditorBuildUsesKistochka), #$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C5' "'#$FA#$A6#$C2#$D2#$C1#$D4#$C9'" '#$D7#$D6#$C9#$D7#$C1#$A4' FPC');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  EditorHostSetCompilerPath('');

  { З╕брати саму Вишню з редактора: той самий F9, без жодних прапорц╕в. }
  if FileExists('ui/src/vyshnia_m0.lpr') then
  begin
    Check(EditorRequestOpen(Wm, ExpandFileName('ui/src/vyshnia_m0.lpr'), Damage),
      #$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$CB#$CF#$C4' '#$F7#$C9#$DB#$CE#$A6'');
    EditorPump(Wm, Damage);
    EditorCommand(Wm, EditorCmdBuild, Damage);
    PumpUntilIdle(240000);
    Check((not EditorBuildIsBusy) and (Pos(#$D5#$D3#$D0#$A6#$C8'', EditorStatusText) > 0),
      #$F7#$C9#$DB#$CE#$D1' '#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D7#$CC#$C1#$D3#$CE#$CF#$C7#$CF' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1'');
  end;

  DeleteFile(HelloPath);
  DeleteFile(SourcePath);
  DeleteFile(FakeCompiler);
  DeleteFile(SlowCompiler);
  RemoveDir(Root);
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failed);
  if Failed > 0 then Halt(1);
end.
