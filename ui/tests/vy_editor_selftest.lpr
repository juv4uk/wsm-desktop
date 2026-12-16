{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подієвий самотест віконного редактора: клавіатура, виділення, скасування й збереження. }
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

begin
  Checks := 0;
  Failed := 0;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;
  Check(not EditorRequestOpen(Wm, '', Damage), 'порожній шлях відхиляється');
  WmAdd(Wm, 12, 12, 80, 40, 3, 'Демо «Про систему»', AppEditor);
  Check(not EditorIsActive(Wm), 'інше вікно з AppEditor не є редактором');

  EditorOpenMemory(Wm, '', '', Damage);
  Check(EditorIsActive(Wm), 'власна клітинкова поверхня визначає редактор');
  Check(WmFindApp(Wm, AppEditor) >= 0, 'редактор відкриває системне вікно');
  EditorOpenMemory(Wm, 'valid.pas',
    'program Demo;'#10'begin end.'#10, Damage);
  EditorCommand(Wm, EditorCmdSyntax, Damage);
  Check(Pos('синтаксис прийнято', EditorStatusText) > 0,
    'Кісточка приймає коректний буфер без зовнішнього процесу');
  Check(EditorDiagnosticCount = 0, 'успішна перевірка очищає діагностики');

  EditorOpenMemory(Wm, 'broken.pas',
    'program Broken;'#10'begin'#10'  if then'#10'end.'#10, Damage);
  EditorCommand(Wm, EditorCmdSyntax, Damage);
  Check((EditorDiagnosticCount = 1) and
    (Pos('Кісточка:', EditorStatusText) > 0),
    'Кісточка відхиляє некоректний синтаксис і показує діагностику');
  Check(EditorBuffer^.Cursor.Line = 2,
    'курсор переходить на рядок синтаксичної помилки');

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
  Check(Err = '', '1-бітний знімок вікна редактора створено');
  EditorOpenMemory(Wm, '', '', Damage);
  Key(Ord('b'), 0);
  Key(Ord('e'), 0);
  Key(Ord('g'), 0);
  Key(Ord('i'), 0);
  Key(Ord('n'), 0);
  Check(EditGetText(EditorBuffer^) = 'begin', 'клавіатурні події вставляють текст');
  Key(kLeft, modShift);
  Key(kLeft, modShift);
  Check(EditHasSelection(EditorBuffer^), 'Shift+стрілка створює виділення');
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'begx', 'набір замінює виділений проміжок');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo відновлює виділений текст');
  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'x', 'Ctrl+A та набір замінюють документ');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo повертає документ');

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'vy-editor-' + IntToStr(GetTickCount64) + '.pas';
  B := EditorBuffer;
  EditSetText(B^, 'unit Demo;'#10'begin'#10'end.'#10);
  Err := EditSaveFile(Path, B^);
  Check(Err = '', 'host створює файл атомарним записом');
  Check(EditorRequestOpen(Wm, Path, Damage), 'редактор приймає Pascal-файл');
  EditorPump(Wm, Damage);
  Check(EditGetText(B^) = 'unit Demo;'#10'begin'#10'end.'#10, 'host завершив відкриття файла');
  Key(Ord('x'), 0);
  EditorRequestSave;
  EditorPump(Wm, Damage);
  Check(not EditModified(B^), 'Save позначає буфер незміненим');
  EditInit(Verify);
  Err := EditLoadFile(Path, Verify);
  Check((Err = '') and (Pos('xunit Demo;', EditGetText(Verify)) = 1),
    'збережений файл читається назад');
  DeleteFile(Path);

  Check(EditorSupportsPath('src/unit.pas') and EditorSupportsPath('main.lpr') and
        not EditorSupportsPath('notes.txt'), 'фільтр типів файлів');
  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
