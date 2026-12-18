{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Под╕╓вий самотест в╕конного редактора: клав╕атура, вид╕лення, скасування й збереження. }
program vy_editor_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_editor, vy_editor_host, vy_editbuf, vy_editfile,
  vy_frame, vy_out;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Path, Err: string;
  I: LongInt;
  B: PEditBuf;
  Verify: TEditBuf;
  F: TFrame;
  SnapshotPath: string;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Key(KeyCode, Mods: LongInt);
begin
  EditorHandleKey(Wm, KeyCode, Mods, Damage);
end;

procedure TestPascalKeywordProjection;
begin
  Check(EditorTokenIsKeyword('begin'), #$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$CB#$CC#$C0#$DE#$CF#$D7#$C5' '#$D3#$CC#$CF#$D7#$CF' FPC');
  Check(EditorTokenIsKeyword('program'), #$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' program');
  Check(EditorTokenIsKeyword(#$D0#$CF#$DE#$C1#$D4#$CF#$CB''), #$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C5' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(EditorTokenIsKeyword(#$F0#$F2#$EF#$E7#$F2#$E1#$ED#$E1''), #$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$A6' '#$CB#$CC#$C0#$DE#$CF#$D7#$A6' '#$D3#$CC#$CF#$D7#$C1' '#$CE#$C5' '#$DE#$D5#$D4#$CC#$C9#$D7#$A6' '#$C4#$CF' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5'');
  Check(EditorTokenIsKeyword(#$FA#$ED#$B6#$EE#$EE#$B6''), #$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C9#$CA' '#$B6' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF' '#$DA#$D7#$CF#$C4#$C9#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$CE#$C9#$D6#$CE#$D8#$CF#$C7#$CF' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5'');
  Check(EditorTokenIsKeyword(#$E6#$F5#$EE#$EB#$E3#$B6#$F1''), #$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(EditorTokenIsKeyword(#$EB#$B6#$EE#$E5#$E3#$F8''), #$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$A6' '#$D7#$C5#$CC#$C9#$CB#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF' '#$DA#$D7#$CF#$C4#$D1#$D4#$D8#$D3#$D1'');
  Check(EditorTokenIsKeyword(#$D7#$CE#$C9#$DA''), #$D0#$C5#$D2#$DB#$C1' '#$DE#$C1#$D3#$D4#$C9#$CE#$C1' '#$C6#$D2#$C1#$DA#$C9' "'#$D7#$CE#$C9#$DA' '#$C4#$CF'" '#$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(EditorTokenIsKeyword(#$CA#$D4#$C9''), #$D0#$C5#$D2#$DB#$C1' '#$DE#$C1#$D3#$D4#$C9#$CE#$C1' '#$C6#$D2#$C1#$DA#$C9' "'#$CA#$D4#$C9' '#$C4#$CF'" '#$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(EditorTokenIsKeyword(#$E4#$EF''), #$C4#$D2#$D5#$C7#$C1' '#$DE#$C1#$D3#$D4#$C9#$CE#$C1' ALGO-'#$C6#$D2#$C1#$DA#$C9' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(not EditorTokenIsKeyword(#$D0#$CF#$DE#$C1#$D4#$CF#$CB'_'#$C4#$C1#$CE#$C9#$C8''),
    #$D0#$A6#$C4#$D2#$D1#$C4#$CF#$CB' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$C7#$CF' '#$CB#$CC#$C0#$DE#$CF#$D7#$CF#$C7#$CF' '#$D3#$CC#$CF#$D7#$C1' '#$CE#$C5' '#$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(not EditorTokenIsKeyword(#$CD#$A6#$CA#$D0#$CF#$DE#$C1#$D4#$CF#$CB''),
    #$CB#$CC#$C0#$DE#$CF#$D7#$C5' '#$D3#$CC#$CF#$D7#$CF' '#$D7#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$A6#$CD#$C5#$CE#$A6' '#$CE#$C5' '#$D0#$A6#$C4#$D3#$D7#$A6#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');
end;

begin
  Checks := 0;
  Failed := 0;
  TestPascalKeywordProjection;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;
  Check(not EditorRequestOpen(Wm, '', Damage), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  WmAdd(Wm, 12, 12, 80, 40, 3, #$E4#$C5#$CD#$CF' "'#$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'"', AppEditor);
  Check(not EditorIsActive(Wm), #$A6#$CE#$DB#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$DA' AppEditor '#$CE#$C5' '#$A4' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$CF#$CD'');

  EditorOpenMemory(Wm, '', '', Damage);
  Check(EditorIsActive(Wm), #$D7#$CC#$C1#$D3#$CE#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$CF#$D7#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$D7#$C9#$DA#$CE#$C1#$DE#$C1#$A4' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2'');
  Check(WmFindApp(Wm, AppEditor) >= 0, #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'');
  EditorOpenMemory(Wm, 'demo.pas',
    'program Demo;'#10'var'#10'  Total: Integer;'#10'begin'#10+
    '  Total := 42; // '#$D0#$D2#$C9#$CB#$CC#$C1#$C4''#10'end.'#10, Damage);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  if DirectoryExists('ui/build') then
    SnapshotPath := 'ui/build/editor-window.pbm'
  else
    SnapshotPath := 'build/editor-window.pbm';
  DeleteFile(SnapshotPath);
  Err := WritePbm(F, SnapshotPath);
  Check(Err = '', '1-'#$C2#$A6#$D4#$CE#$C9#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$D7#$A6#$CB#$CE#$C1' '#$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2#$C1' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'');
  EditorOpenMemory(Wm, '', '', Damage);
  Key(Ord('b'), 0);
  Key(Ord('e'), 0);
  Key(Ord('g'), 0);
  Key(Ord('i'), 0);
  Key(Ord('n'), 0);
  Check(EditGetText(EditorBuffer^) = 'begin', #$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$CE#$A6' '#$D0#$CF#$C4#$A6#$A7' '#$D7#$D3#$D4#$C1#$D7#$CC#$D1#$C0#$D4#$D8' '#$D4#$C5#$CB#$D3#$D4'');
  Key(kLeft, modShift);
  Key(kLeft, modShift);
  Check(EditHasSelection(EditorBuffer^), 'Shift+'#$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CE#$D1'');
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'begx', #$CE#$C1#$C2#$A6#$D2' '#$DA#$C1#$CD#$A6#$CE#$C0#$A4' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$C9#$CA' '#$D0#$D2#$CF#$CD#$A6#$D6#$CF#$CB'');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'');
  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'x', 'Ctrl+A '#$D4#$C1' '#$CE#$C1#$C2#$A6#$D2' '#$DA#$C1#$CD#$A6#$CE#$C0#$C0#$D4#$D8' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4'');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4'');

  { Скасування й повтор мають називати св╕й п╕дсумок. Ран╕ше результат
    EditUndo/EditRedo в╕дкидався, ╕ Ctrl+Z на порожн╕й ╕стор╕╖ давав
    повну тишу - людина не знала, чи натиснула взагал╕. }
  { Спустошу╓мо ╕стор╕ю: доки скасування не скаже, що робити н╕чого. }
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Pos(#$CE#$A6#$DE#$CF#$C7#$CF'', EditorStatusText) > 0,
    #$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');
  EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos(#$F0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CF'', EditorStatusText) > 0,
    #$D5#$D3#$D0#$A6#$DB#$CE#$C9#$CA' '#$D0#$CF#$D7#$D4#$CF#$D2' '#$CB#$C1#$D6#$C5' '#$D0#$D2#$CF' '#$C3#$C5'');
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos(#$CE#$A6#$DE#$CF#$C7#$CF'', EditorStatusText) > 0,
    #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$CF#$D7#$D4#$CF#$D2' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'vy-editor-' + IntToStr(GetTickCount64) + '.pas';
  B := EditorBuffer;
  EditSetText(B^, 'unit Demo;'#10'begin'#10'end.'#10);
  Err := EditSaveFile(Path, B^);
  Check(Err = '', 'host '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$C6#$C1#$CA#$CC' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$C9#$CD' '#$DA#$C1#$D0#$C9#$D3#$CF#$CD'');
  Check(EditorRequestOpen(Wm, Path, Damage), #$D2#$C5#$C4#$C1#$CB#$D4#$CF#$D2' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' Pascal-'#$C6#$C1#$CA#$CC'');
  EditorPump(Wm, Damage);
  Check(EditGetText(B^) = 'unit Demo;'#10'begin'#10'end.'#10, 'host '#$DA#$C1#$D7#$C5#$D2#$DB#$C9#$D7' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$C6#$C1#$CA#$CC#$C1'');
  Key(Ord('x'), 0);
  EditorRequestSave;
  EditorPump(Wm, Damage);
  Check(not EditModified(B^), 'Save '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$C2#$D5#$C6#$C5#$D2' '#$CE#$C5#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CD'');
  EditInit(Verify);
  Err := EditLoadFile(Path, Verify);
  Check((Err = '') and (Pos('xunit Demo;', EditGetText(Verify)) = 1),
    #$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'');
  DeleteFile(Path);

  Check(EditorSupportsPath('src/unit.pas') and EditorSupportsPath('main.lpr') and
        not EditorSupportsPath('notes.txt'), #$C6#$A6#$CC#$D8#$D4#$D2' '#$D4#$C9#$D0#$A6#$D7' '#$C6#$C1#$CA#$CC#$A6#$D7'');
  WriteLn(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failed);
  if Failed > 0 then
    Halt(1);
end.
