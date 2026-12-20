{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Под╕╓вий самотест в╕конного редактора: клав╕атура, вид╕лення, скасування й збереження. }
program vy_editor_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check(EditorTokenIsKeyword('begin'), 'п╕дсв╕чування збер╕га╓ ключове слово FPC');
  Check(EditorTokenIsKeyword('program'), 'п╕дсв╕чування збер╕га╓ program');
  Check(EditorTokenIsKeyword('початок'), 'укра╖нське початок розп╕зна╓ться');
  Check(EditorTokenIsKeyword('ПРОГРАМА'), 'укра╖нськ╕ ключов╕ слова не чутлив╕ до рег╕стру');
  Check(EditorTokenIsKeyword('ЗМ╤НН╤'), 'кириличний ╤ коректно зводиться до нижнього рег╕стру');
  Check(EditorTokenIsKeyword('ФУНКЦ╤Я'), 'укра╖нська функц╕я розп╕зна╓ться');
  Check(EditorTokenIsKeyword('К╤НЕЦЬ'), 'кириличн╕ велик╕ л╕тери коректно зводяться');
  Check(EditorTokenIsKeyword('вниз'), 'перша частина фрази "вниз до" п╕дсв╕чу╓ться');
  Check(EditorTokenIsKeyword('йти'), 'перша частина фрази "йти до" п╕дсв╕чу╓ться');
  Check(EditorTokenIsKeyword('ДО'), 'друга частина ALGO-фрази розп╕зна╓ться');
  Check(not EditorTokenIsKeyword('початок_даних'),
    'п╕дрядок укра╖нського ключового слова не п╕дсв╕чу╓ться');
  Check(not EditorTokenIsKeyword('м╕йпочаток'),
    'ключове слово всередин╕ ╕мен╕ не п╕дсв╕чу╓ться');
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failed := 0;
  TestPascalKeywordProjection;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;
  Check(not EditorRequestOpen(Wm, '', Damage), 'порожн╕й шлях в╕дхиля╓ться');
  WmAdd(Wm, 12, 12, 80, 40, 3, 'Демо "Про систему"', AppEditor);
  Check(not EditorIsActive(Wm), '╕нше в╕кно з AppEditor не ╓ редактором');

  EditorOpenMemory(Wm, '', '', Damage);
  Check(EditorIsActive(Wm), 'власна кл╕тинкова поверхня визнача╓ редактор');
  Check(WmFindApp(Wm, AppEditor) >= 0, 'редактор в╕дкрива╓ системне в╕кно');
  EditorOpenMemory(Wm, 'demo.pas',
    'program Demo;'#10'var'#10'  Total: Integer;'#10'begin'#10+
    '  Total := 42; // приклад'#10'end.'#10, Damage);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  if DirectoryExists('ui/build') then
    SnapshotPath := 'ui/build/editor-window.pbm'
  else
    SnapshotPath := 'build/editor-window.pbm';
  DeleteFile(SnapshotPath);
  Err := WritePbm(F, SnapshotPath);
  Check(Err = '', '1-б╕тний зн╕мок в╕кна редактора створено');
  EditorOpenMemory(Wm, '', '', Damage);
  Key(Ord('b'), 0);
  Key(Ord('e'), 0);
  Key(Ord('g'), 0);
  Key(Ord('i'), 0);
  Key(Ord('n'), 0);
  Check(EditGetText(EditorBuffer^) = 'begin', 'клав╕атурн╕ под╕╖ вставляють текст');
  Key(kLeft, modShift);
  Key(kLeft, modShift);
  Check(EditHasSelection(EditorBuffer^), 'Shift+стр╕лка створю╓ вид╕лення');
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'begx', 'наб╕р зам╕ню╓ вид╕лений пром╕жок');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo в╕дновлю╓ вид╕лений текст');
  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'x', 'Ctrl+A та наб╕р зам╕нюють документ');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo поверта╓ документ');

  { Скасування й повтор мають називати св╕й п╕дсумок. Ран╕ше результат
    EditUndo/EditRedo в╕дкидався, ╕ Ctrl+Z на порожн╕й ╕стор╕╖ давав
    повну тишу - людина не знала, чи натиснула взагал╕. }
  { Спустошу╓мо ╕стор╕ю: доки скасування не скаже, що робити н╕чого. }
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Pos('н╕чого', EditorStatusText) > 0,
    'порожн╓ скасування назива╓ причину');
  EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos('Повторено', EditorStatusText) > 0,
    'усп╕шний повтор каже про це');
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos('н╕чого', EditorStatusText) > 0,
    'порожн╕й повтор назива╓ причину');

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'vy-editor-' + IntToStr(GetTickCount64) + '.pas';
  B := EditorBuffer;
  EditSetText(B^, 'unit Demo;'#10'begin'#10'end.'#10);
  Err := EditSaveFile(Path, B^);
  Check(Err = '', 'host створю╓ файл атомарним записом');
  Check(EditorRequestOpen(Wm, Path, Damage), 'редактор прийма╓ Pascal-файл');
  EditorPump(Wm, Damage);
  Check(EditGetText(B^) = 'unit Demo;'#10'begin'#10'end.'#10, 'host завершив в╕дкриття файла');
  Key(Ord('x'), 0);
  EditorRequestSave;
  EditorPump(Wm, Damage);
  Check(not EditModified(B^), 'Save познача╓ буфер незм╕неним');
  EditInit(Verify);
  Err := EditLoadFile(Path, Verify);
  Check((Err = '') and (Pos('xunit Demo;', EditGetText(Verify)) = 1),
    'збережений файл чита╓ться назад');
  DeleteFile(Path);

  Check(EditorSupportsPath('src/unit.pas') and EditorSupportsPath('main.lpr') and
        not EditorSupportsPath('notes.txt'), 'ф╕льтр тип╕в файл╕в');
  WriteLn('перев╕рок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
