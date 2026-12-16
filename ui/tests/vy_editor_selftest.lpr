{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Наскрізний самотест вікна Pascal-редактора (#1473):
  Commander-independent open, клавіатура, мишаче виділення, undo/redo,
  host save та кадр 1-бітного вікна.
}
program vy_editor_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes,
  vy_region, vy_frame, vy_wm, vy_scene, vy_events, vy_cmd, vy_cells,
  vy_editor, vy_editor_host, vy_out;

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Checks, Fails: LongInt;
  SourcePath, ShotPath, SourceText, ReadBack: string;
  EditorIndex: LongInt;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS ', Name)
  else
  begin
    Inc(Fails);
    WriteLn('  FAIL ', Name);
  end;
end;

procedure WriteFile(const Path, Data: string);
var
  S: TFileStream;
begin
  S := TFileStream.Create(Path, fmCreate);
  try
    if Data <> '' then
      S.WriteBuffer(Data[1], Length(Data));
  finally
    S.Free;
  end;
end;

function ReadFile(const Path: string): string;
var
  S: TFileStream;
begin
  Result := '';
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

begin
  Checks := 0;
  Fails := 0;
  SourcePath := 'ui/build/vy-editor-sample.pas';
  ShotPath := 'ui/build/vy-editor-window.pbm';
  SourceText :=
    'program EditorSample;'#10 +
    'begin'#10 +
    '  Writeln(''Вишня'');'#10 +
    '  // коментар'#10 +
    'end.'#10;

  ForceDirectories('ui/build');
  if FileExists(SourcePath) then DeleteFile(SourcePath);
  if FileExists(ShotPath) then DeleteFile(ShotPath);
  WriteFile(SourcePath, SourceText);

  EditorHostBind;
  BuildStartDesktop(Wm, Frame);
  WmResize(Wm, 480, 270);
  FrameInit(Frame, 480, 270);
  RegInit(Reg);
  RegisterStandard(Reg);
  SetLength(Damage, 0);

  EditorOpenFile(Wm, SourcePath, Damage);
  EditorIndex := WmFindApp(Wm, AppEditor);
  Check(EditorIndex >= 0, 'відкривається справжнє вікно редактора');
  Check(EditorText = SourceText, 'файл прочитано байт у байт');
  Check(EditorPath = SourcePath, 'редактор знає шлях файла');
  Check(not EditorModified, 'відкритий файл чистий');

  { Клавіатурний ввід і скасування. }
  EditorKey(Wm, kEnd, modCtrl, Damage);
  EditorKey(Wm, Ord('x'), 0, Damage);
  Check(EditorText = SourceText + 'x', 'клавіатурне введення змінює буфер');
  Check(EditorModified, 'після введення файл позначений зміненим');
  EditorKey(Wm, kLeft, modShift, Damage);
  EditorCommand(Wm, ecCut, Damage);
  Check(EditorText = SourceText, 'Shift+Left і Вирізати виділяють байт символу');
  EditorCommand(Wm, ecUndo, Damage);
  Check(EditorText = SourceText + 'x', 'Undo повертає вирізане');
  EditorCommand(Wm, ecRedo, Damage);
  Check(EditorText = SourceText, 'Redo повторює вирізання');
  EditorCommand(Wm, ecUndo, Damage);

  { Виділення мишею на поверхні клітинок, не в окремому віджеті. }
  EditorIndex := WmFindApp(Wm, AppEditor);
  Check(EditorIndex >= 0, 'редактор лишився відкритим після undo');
  EditorMouse(Wm, evMouseDown,
    Wm.Win[EditorIndex].X + 1 + (EditorGutterCols * CellW) + 3,
    Wm.Win[EditorIndex].Y + TitleH + 3, Damage);
  EditorMouse(Wm, evMouseMove,
    Wm.Win[EditorIndex].X + 1 + (EditorGutterCols * CellW) + (2 * CellW) + 3,
    Wm.Win[EditorIndex].Y + TitleH + 3, Damage);
  EditorMouse(Wm, evMouseUp, 0, 0, Damage);
  EditorCommand(Wm, ecCut, Damage);
  Check(EditorText <> SourceText + 'x', 'миша створює виділення у тексті');
  EditorCommand(Wm, ecUndo, Damage);
  Check(EditorText = SourceText + 'x', 'Undo відновлює мишаче вирізання');

  { Збереження проходить через host adapter і наявний атомарний EditSaveFile. }
  EditorKey(Wm, kEnd, 0, Damage);
  EditorKey(Wm, Ord('y'), 0, Damage);
  EditorCommand(Wm, ecSave, Damage);
  Check(not EditorModified, 'успішне збереження знімає modified');
  ReadBack := ReadFile(SourcePath);
  Check(ReadBack = SourceText + 'xy', 'збережені байти збігаються з буфером');

  WmPaintAll(Wm, Frame);
  Check(WritePbm(Frame, ShotPath) = '', 'знято PBM кадр із вікном редактора');

  if FileExists(SourcePath) then DeleteFile(SourcePath);
  if Fails = 0 then
    WriteLn('vy_editor: ', Checks, ' перевірок пройшли; screenshot=', ShotPath)
  else
  begin
    WriteLn('vy_editor: провалів ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
