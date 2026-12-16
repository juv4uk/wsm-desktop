{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подієвий самотест віконного редактора: клавіатура, виділення, скасування й збереження. }
program vy_editor_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_events, vy_editor, vy_editor_host, vy_editbuf, vy_editfile;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Path, Err: string;
  B: PEditBuf;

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
  EditorRequestOpen(Wm, '', Damage); { некоректний шлях відхиляється без I/O }
  Check(WmFindApp(Wm, AppEditor) < 0, 'порожній шлях не створює вікно');

  EditorOpenMemory(Wm, '', '', Damage);
  Check(WmFindApp(Wm, AppEditor) >= 0, 'редактор відкриває системне вікно');
  Key(Ord('b'), 0);
  Key(Ord('e'), 0);
  Key(Ord('g'), 0);
  Key(Ord('i'), 0);
  Key(Ord('n'), 0);
  Check(EditGetText(EditorBuffer^) = 'begin', 'клавіатурні події вставляють текст');
  Key(kLeft, modShift);
  Key(kLeft, modShift);
  Check(EditHasSelection(EditorBuffer^), 'Shift+стрілка створює виділення');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'beg' + 'in', 'скасування не пошкоджує текст');
  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'x', 'набір замінює виділення');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo відновлює початковий текст');

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'vy-editor-' + IntToStr(GetTickCount64) + '.pas';
  B := EditorBuffer;
  EditSetText(B^, 'unit Demo;'#10'begin'#10'end.'#10);
  EditorRequestOpen(Wm, Path, Damage); { шлях задається окремим save нижче }
  { EditorRequestOpen читає файл, тому для нового файла встановлюємо шлях через
    тимчасове створення початкового вмісту і повторно відкриваємо його. }
  Err := EditSaveFile(Path, B^);
  Check(Err = '', 'host атомарно створює Pascal-файл');
  EditMarkSaved(B^);
  EditType(B^, '{x}');
  EditorRequestSave;
  EditorPump(Wm, Damage);
  Check(not EditModified(B^), 'Save позначає буфер незміненим');
  Err := EditLoadFile(Path, B^);
  Check((Err = '') and (Pos('{x}', EditGetText(B^)) > 0), 'збережений файл читається назад');
  DeleteFile(Path);

  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
