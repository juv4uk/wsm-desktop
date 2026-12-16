{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Віконний редактор Pascal «Вишні» (#1473).

  Буфер і файлова семантика належать vy_editbuf/vy_editfile. Цей модуль малює
  поверхню, обробляє клавіатуру/мишу та передає файлові дії host callback-у.
  У ньому немає процесу, протоколу, файлового API чи другої моделі тексту.
}
unit vy_editor;

{$mode objfpc}{$H+}

interface

uses
  vy_editbuf, vy_cells, vy_wm, vy_region, vy_events;

const
  AppEditor = 3;

  ecNew = 1;
  ecOpen = 2;
  ecSave = 3;
  ecSaveAs = 4;
  ecUndo = 5;
  ecRedo = 6;
  ecCut = 7;
  ecCopy = 8;
  ecPaste = 9;
  ecSelectAll = 10;
  ecFind = 11;
  ecFindNext = 12;
  EditorGutterCols = 5;

type
  TEditorFileAction = (efaLoad, efaSave);
  TEditorFileHandler = function(Action: TEditorFileAction; const Path: string;
    var B: TEditBuf): string;

procedure EditorSetFileHandler(Handler: TEditorFileHandler);
procedure EditorOpenText(var Wm: TWm; const Text, Title: string; var Damage: TRegion);
procedure EditorOpenFile(var Wm: TWm; const Path: string; var Damage: TRegion);
procedure EditorKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion);
procedure EditorMouse(var Wm: TWm; Kind, X, Y: LongInt; var Damage: TRegion);
procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
procedure EditorTake(var Wm: TWm; var Damage: TRegion);
function EditorText: string;
function EditorPath: string;
function EditorModified: Boolean;

implementation

uses
  vy_text, vy_layout, vy_ctrl;

const
  GridCols = 66; { 66 × 7 + рамка вміщується у полотно 480 px }
  GridRows = 23;
  GutterCols = EditorGutterCols;
  TextCols = GridCols - GutterCols;
  StatusRow = GridRows - 1;
  CmdBase = CmdAppBase;

  FindDialog = 3;
  OpenDialog = 1;
  SaveDialog = 2;

var
  Buffer: TEditBuf;
  Surface: TCellGrid;
  Initialized: Boolean = False;
  Selecting: Boolean = False;
  CurrentPath: string = '';
  CurrentTitle: string = 'Новий файл';
  StatusText: string = '';
  ClipboardText: string = '';
  LastFind: string = '';
  TopLine: LongInt = 0;
  LeftColumn: LongInt = 0;
  PathDialog: TDialog;
  PathDialogId: LongInt = 0;
  PathField: LongInt = -1;
  PendingDialog: LongInt = 0;
  FileHandler: TEditorFileHandler = nil;

function IntText(Value: LongInt): string;
var
  N: LongInt;
begin
  if Value = 0 then
    Exit('0');
  Result := '';
  N := Value;
  if N < 0 then
    N := -N;
  while N > 0 do
  begin
    Result := Chr(Ord('0') + (N mod 10)) + Result;
    N := N div 10;
  end;
  if Value < 0 then
    Result := '-' + Result;
end;

function MaxI(A, B: LongInt): LongInt;
begin
  if A > B then Result := A else Result := B;
end;

function PositionBefore(const A, B: TEditPos): Boolean;
begin
  Result := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
end;

function SelectionBounds(out A, B: TEditPos): Boolean;
begin
  Result := EditHasSelection(Buffer);
  if not Result then
    Exit;
  if PositionBefore(Buffer.Cursor, Buffer.Anchor) then
  begin
    A := Buffer.Cursor;
    B := Buffer.Anchor;
  end
  else
  begin
    A := Buffer.Anchor;
    B := Buffer.Cursor;
  end;
end;

function IsAsciiLetter(C: Byte): Boolean;
begin
  Result := ((C >= Ord('a')) and (C <= Ord('z'))) or
    ((C >= Ord('A')) and (C <= Ord('Z')));
end;

function IsIdentStart(C: Byte): Boolean;
begin
  Result := IsAsciiLetter(C) or (C = Ord('_')) or (C >= $80);
end;

function IsIdentPart(C: Byte): Boolean;
begin
  Result := IsIdentStart(C) or ((C >= Ord('0')) and (C <= Ord('9')));
end;

function LowerAscii(const S: string): string;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

function IsKeyword(const Token: string): Boolean;
var
  S: string;
begin
  S := LowerAscii(Token);
  Result :=
    (S = 'absolute') or (S = 'abstract') or (S = 'and') or (S = 'array') or
    (S = 'as') or (S = 'asm') or (S = 'assembler') or (S = 'begin') or
    (S = 'break') or (S = 'case') or (S = 'class') or (S = 'const') or
    (S = 'constructor') or (S = 'continue') or (S = 'destructor') or
    (S = 'dispinterface') or (S = 'div') or (S = 'do') or (S = 'downto') or
    (S = 'else') or (S = 'end') or (S = 'except') or (S = 'exports') or
    (S = 'external') or (S = 'far') or (S = 'file') or (S = 'finalization') or
    (S = 'finally') or (S = 'for') or (S = 'forward') or (S = 'function') or
    (S = 'goto') or (S = 'if') or (S = 'implementation') or (S = 'in') or
    (S = 'inherited') or (S = 'initialization') or (S = 'inline') or
    (S = 'interface') or (S = 'is') or (S = 'label') or (S = 'library') or
    (S = 'mod') or (S = 'nil') or (S = 'not') or (S = 'object') or
    (S = 'of') or (S = 'or') or (S = 'out') or (S = 'packed') or
    (S = 'procedure') or (S = 'program') or (S = 'property') or
    (S = 'raise') or (S = 'record') or (S = 'repeat') or (S = 'resourcestring') or
    (S = 'set') or (S = 'shl') or (S = 'shr') or (S = 'static') or
    (S = 'then') or (S = 'threadvar') or (S = 'to') or (S = 'try') or
    (S = 'type') or (S = 'unit') or (S = 'until') or (S = 'uses') or
    (S = 'var') or (S = 'while') or (S = 'with') or (S = 'xor');
end;

procedure MarkRange(var Attrs: array of LongInt; First, Last, Attr: LongInt);
var
  I: LongInt;
begin
  if First < 1 then First := 1;
  if Last > High(Attrs) then Last := High(Attrs);
  for I := First to Last do
    Attrs[I] := Attr;
end;

{ Attrs індексується байтами рядка; Block зберігає тип коментаря між рядками. }
procedure HighlightLine(const S: string; var Block: LongInt; var Attrs: array of LongInt);
var
  P, Start, Q: LongInt;
  Token: string;
  C: Byte;
begin
  P := 1;
  while P <= Length(S) do
  begin
    if Block <> 0 then
    begin
      Start := P;
      if (Block = 1) and (S[P] = '}') then
      begin
        MarkRange(Attrs, Start, P, AttrDim);
        Block := 0;
        Inc(P);
      end
      else if (Block = 2) and (P < Length(S)) and (S[P] = '*') and (S[P + 1] = ')') then
      begin
        MarkRange(Attrs, Start, P + 1, AttrDim);
        Block := 0;
        Inc(P, 2);
      end
      else
      begin
        MarkRange(Attrs, P, P, AttrDim);
        Inc(P);
      end;
      Continue;
    end;

    if S[P] = '{' then
    begin
      Block := 1;
      MarkRange(Attrs, P, P, AttrDim);
      Inc(P);
      Continue;
    end;
    if (P < Length(S)) and (S[P] = '(') and (S[P + 1] = '*') then
    begin
      Block := 2;
      MarkRange(Attrs, P, P + 1, AttrDim);
      Inc(P, 2);
      Continue;
    end;
    if (P < Length(S)) and (S[P] = '/') and (S[P + 1] = '/') then
    begin
      MarkRange(Attrs, P, Length(S), AttrDim);
      Break;
    end;
    if S[P] = '''' then
    begin
      Start := P;
      Inc(P);
      while P <= Length(S) do
      begin
        if S[P] = '''' then
        begin
          if (P < Length(S)) and (S[P + 1] = '''') then
            Inc(P, 2)
          else
          begin
            Inc(P);
            Break;
          end;
        end
        else
          Inc(P);
      end;
      MarkRange(Attrs, Start, P - 1, AttrUnderline);
      Continue;
    end;
    C := Ord(S[P]);
    if IsIdentStart(C) then
    begin
      Start := P;
      Inc(P);
      while P <= Length(S) do
      begin
        C := Ord(S[P]);
        if IsIdentPart(C) then Inc(P) else Break;
      end;
      Token := Copy(S, Start, P - Start);
      if IsKeyword(Token) then
        MarkRange(Attrs, Start, P - 1, AttrInverse);
      Continue;
    end;
    Inc(P);
  end;
end;

function SelectedByte(const A, B: TEditPos; Line, FirstByte, LastByte: LongInt): Boolean;
begin
  Result := False;
  if Line < A.Line then Exit;
  if Line > B.Line then Exit;
  if (Line = A.Line) and (LastByte <= A.Col) then Exit;
  if (Line = B.Line) and (FirstByte >= B.Col) then Exit;
  Result := True;
end;

procedure EnsureVisible;
var
  Col, Rows: LongInt;
begin
  Rows := StatusRow;
  if Rows < 1 then Rows := 1;
  if Buffer.Cursor.Line < TopLine then
    TopLine := Buffer.Cursor.Line;
  if Buffer.Cursor.Line >= TopLine + Rows then
    TopLine := Buffer.Cursor.Line - Rows + 1;
  if TopLine < 0 then TopLine := 0;
  Col := EditColumn(Buffer, Buffer.Cursor);
  if Col < LeftColumn then
    LeftColumn := Col;
  if Col >= LeftColumn + TextCols then
    LeftColumn := Col - TextCols + 1;
  if LeftColumn < 0 then
    LeftColumn := 0;
end;

procedure Render;
var
  R, L, I, P, Cp, ChCol, ScreenCol, StartByte, Attr, Block: LongInt;
  LineText, NumberText, Status: string;
  Attrs: array of LongInt;
  A, B: TEditPos;
  HasSel, CursorDrawn: Boolean;
begin
  if not Initialized then Exit;
  EnsureVisible;
  GridClear(Surface);
  Block := 0;
  HasSel := SelectionBounds(A, B);
  for L := 0 to TopLine + StatusRow - 1 do
  begin
    if L >= EditLineCount(Buffer) then
      LineText := ''
    else
      LineText := EditLineText(Buffer, L);
    SetLength(Attrs, Length(LineText) + 1);
    for I := 0 to High(Attrs) do Attrs[I] := 0;
    HighlightLine(LineText, Block, Attrs);
    if L < TopLine then
      Continue;
    R := L - TopLine;
    if R >= StatusRow then Break;
    NumberText := IntText(L + 1);
    while Length(NumberText) < GutterCols - 1 do
      NumberText := ' ' + NumberText;
    GridText(Surface, 0, R, NumberText, AttrDim);
    P := 1;
    ChCol := 0;
    ScreenCol := 0;
    CursorDrawn := False;
    while P <= Length(LineText) do
    begin
      StartByte := P;
      Cp := NextCodePoint(LineText, P);
      if (ChCol >= LeftColumn) and (ScreenCol < TextCols) then
      begin
        Attr := Attrs[StartByte];
        if HasSel and SelectedByte(A, B, L, StartByte - 1, P - 1) then
          Attr := Attr or AttrInverse;
        if (Buffer.Cursor.Line = L) and (Buffer.Cursor.Col = StartByte - 1) then
        begin
          Attr := Attr or AttrInverse;
          CursorDrawn := True;
        end;
        GridPut(Surface, GutterCols + ScreenCol, R, Cp, Attr);
        Inc(ScreenCol);
      end;
      Inc(ChCol);
    end;
    if (Buffer.Cursor.Line = L) and (not CursorDrawn) and
       (Buffer.Cursor.Col = Length(LineText)) and (ScreenCol < TextCols) and
       (ChCol >= LeftColumn) then
      GridPut(Surface, GutterCols + ChCol - LeftColumn, R, 32, AttrInverse);
  end;

  if StatusText <> '' then
    Status := StatusText
  else
  begin
    Status := 'РЯД ' + IntText(Buffer.Cursor.Line + 1) +
      '  КОЛ ' + IntText(EditColumn(Buffer, Buffer.Cursor) + 1);
    if EditModified(Buffer) then Status := Status + '  *';
    if CurrentPath <> '' then Status := Status + '  ' + CurrentPath;
  end;
  GridText(Surface, 0, StatusRow, FitText(Status, GridPixelW(Surface)), AttrInverse);
end;

procedure DamageEditor(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WmFindApp(Wm, AppEditor);
  if I < 0 then Exit;
  Render;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure RegisterMenu(var Wm: TWm);
begin
  if Wm.Apps[AppEditor].Name <> '' then Exit;
  WmAppSetName(Wm, AppEditor, 'Редактор Pascal');
  WmAppSetMenuName(Wm, AppEditor, 0, 'Файл');
  WmAppSetMenuName(Wm, AppEditor, 1, 'Правка');
  WmAppAddItem(Wm, AppEditor, 0, 'Створити', 'Ctrl+N', CmdBase + ecNew);
  WmAppAddItem(Wm, AppEditor, 0, 'Відкрити', 'Ctrl+O', CmdBase + ecOpen);
  WmAppAddItem(Wm, AppEditor, 0, 'Зберегти', 'Ctrl+S', CmdBase + ecSave);
  WmAppAddItem(Wm, AppEditor, 0, 'Зберегти як', 'Ctrl+Shift+S', CmdBase + ecSaveAs);
  WmAppAddItem(Wm, AppEditor, 0, 'Закрити', 'Alt+F4', cmClose);
  WmAppAddItem(Wm, AppEditor, 1, 'Скасувати', 'Ctrl+Z', CmdBase + ecUndo);
  WmAppAddItem(Wm, AppEditor, 1, 'Повторити', 'Ctrl+Y', CmdBase + ecRedo);
  WmAppAddItem(Wm, AppEditor, 1, 'Вирізати', 'Ctrl+X', CmdBase + ecCut);
  WmAppAddItem(Wm, AppEditor, 1, 'Копіювати', 'Ctrl+C', CmdBase + ecCopy);
  WmAppAddItem(Wm, AppEditor, 1, 'Вставити', 'Ctrl+V', CmdBase + ecPaste);
  WmAppAddItem(Wm, AppEditor, 1, 'Виділити все', 'Ctrl+A', CmdBase + ecSelectAll);
  WmAppAddItem(Wm, AppEditor, 1, 'Знайти', 'Ctrl+F', CmdBase + ecFind);
  WmAppAddItem(Wm, AppEditor, 1, 'Далі', 'F3', CmdBase + ecFindNext);
end;

procedure ShowWindow(var Wm: TWm; var Damage: TRegion);
var
  X, Y: LongInt;
begin
  RegisterMenu(Wm);
  if WmFindApp(Wm, AppEditor) >= 0 then
  begin
    WmRaiseApp(Wm, AppEditor, Damage);
    WmMenuReload(Wm);
    DamageEditor(Wm, Damage);
    Exit;
  end;
  X := (Wm.ScreenW - (GridPixelW(Surface) + 2)) div 2;
  Y := (Wm.ScreenH - (TitleH + GridPixelH(Surface) + 1)) div 2;
  if Y < MenuBarH + 2 then Y := MenuBarH + 2;
  if X < 0 then X := 0;
  Render;
  if WmAddSurface(Wm, X, Y, @Surface, CurrentTitle, AppEditor) then
  begin
    WmMenuReload(Wm);
    DamageEditor(Wm, Damage);
  end
  else
    StatusText := 'Не вдалося створити вікно редактора.';
end;

procedure EditorSetFileHandler(Handler: TEditorFileHandler);
begin
  FileHandler := Handler;
end;

procedure InitEditor;
begin
  if Initialized then Exit;
  EditInit(Buffer);
  GridInit(Surface, GridCols, GridRows);
  Initialized := True;
  TopLine := 0;
  LeftColumn := 0;
end;

procedure EditorOpenText(var Wm: TWm; const Text, Title: string; var Damage: TRegion);
begin
  InitEditor;
  EditSetText(Buffer, Text);
  EditMarkSaved(Buffer);
  CurrentPath := '';
  CurrentTitle := Title;
  StatusText := '';
  TopLine := 0;
  LeftColumn := 0;
  ShowWindow(Wm, Damage);
end;

procedure EditorOpenFile(var Wm: TWm; const Path: string; var Damage: TRegion);
var
  ErrorText: string;
begin
  InitEditor;
  if EditModified(Buffer) then
  begin
    StatusText := 'Спершу збережіть поточний файл.';
    DamageEditor(Wm, Damage);
    Exit;
  end;
  if not Assigned(FileHandler) then
    ErrorText := 'Файловий host не підключений.'
  else
    ErrorText := FileHandler(efaLoad, Path, Buffer);
  if ErrorText <> '' then
  begin
    StatusText := ErrorText;
    if WmFindApp(Wm, AppEditor) < 0 then
      ShowWindow(Wm, Damage)
    else
      DamageEditor(Wm, Damage);
    Exit;
  end;
  CurrentPath := Path;
  CurrentTitle := Path;
  StatusText := '';
  TopLine := 0;
  LeftColumn := 0;
  ShowWindow(Wm, Damage);
end;

procedure OpenPathDialog(var Wm: TWm; Mode: LongInt; var Damage: TRegion);
var
  W, H, X, Y: LongInt;
  Initial, CaptionText: string;
begin
  if PathDialogId <> 0 then Exit;
  DlgInit(PathDialog);
  PathDialog.CancelCmd := 2;
  if Mode = FindDialog then
  begin
    CaptionText := 'Знайти';
    Initial := LastFind;
    DlgLabel(PathDialog, 8, 5, 'Текст пошуку:');
  end
  else
  begin
    Initial := CurrentPath;
    if Mode = OpenDialog then CaptionText := 'Відкрити файл'
    else CaptionText := 'Зберегти файл';
    DlgLabel(PathDialog, 8, 5, 'Шлях до файла:');
  end;
  PathField := DlgField(PathDialog, 8, 17, 202, Initial);
  DlgButton(PathDialog, 8, 37, 88, 'Гаразд', 1, True);
  DlgButton(PathDialog, 108, 37, 88, 'Скасувати', 2, False);
  W := 220;
  H := 58;
  X := (Wm.ScreenW - W - 2) div 2;
  Y := (Wm.ScreenH - TitleH - H - 1) div 2;
  if Y < MenuBarH + 2 then Y := MenuBarH + 2;
  PendingDialog := Mode;
  if WmAddDialog(Wm, X, Y, W, H, @PathDialog, CaptionText, AppEditor) then
    PathDialogId := Wm.Win[Wm.Count - 1].Id
  else
  begin
    PendingDialog := 0;
    StatusText := 'Не вдалося відкрити діалог.';
    DamageEditor(Wm, Damage);
  end;
end;

procedure SaveCurrent(var Wm: TWm; var Damage: TRegion);
var
  ErrorText: string;
begin
  if CurrentPath = '' then
  begin
    OpenPathDialog(Wm, SaveDialog, Damage);
    Exit;
  end;
  if not Assigned(FileHandler) then
    ErrorText := 'Файловий host не підключений.'
  else
    ErrorText := FileHandler(efaSave, CurrentPath, Buffer);
  if ErrorText = '' then
    StatusText := 'Збережено.'
  else
    StatusText := ErrorText;
  DamageEditor(Wm, Damage);
end;

procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
begin
  InitEditor;
  if PathDialogId <> 0 then Exit;
  StatusText := '';
  case Cmd of
    ecNew:
      if EditModified(Buffer) then
        StatusText := 'Є незбережені зміни — спершу збережіть файл.'
      else
      begin
        EditSetText(Buffer, '');
        CurrentPath := '';
        CurrentTitle := 'Новий файл';
        TopLine := 0;
        LeftColumn := 0;
      end;
    ecOpen:
      OpenPathDialog(Wm, OpenDialog, Damage);
    ecSave:
      SaveCurrent(Wm, Damage);
    ecSaveAs:
      OpenPathDialog(Wm, SaveDialog, Damage);
    ecUndo:
      if not EditUndo(Buffer) then StatusText := 'Немає що скасовувати.';
    ecRedo:
      if not EditRedo(Buffer) then StatusText := 'Немає що повторювати.';
    ecCut:
      if EditHasSelection(Buffer) then
      begin
        ClipboardText := EditSelectedText(Buffer);
        EditBackspace(Buffer);
      end;
    ecCopy:
      if EditHasSelection(Buffer) then
        ClipboardText := EditSelectedText(Buffer);
    ecPaste:
      if ClipboardText <> '' then EditInsert(Buffer, ClipboardText);
    ecSelectAll:
      EditSelectAll(Buffer);
    ecFind:
      OpenPathDialog(Wm, FindDialog, Damage);
    ecFindNext:
      if (LastFind = '') or not EditFind(Buffer, LastFind, False, False) then
        StatusText := 'Збігів більше немає.';
  else
    Exit;
  end;
  DamageEditor(Wm, Damage);
end;

procedure EditorKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion);
var
  S: string;
  Extend: Boolean;
begin
  if ActiveApp(Wm) <> AppEditor then Exit;
  Extend := (Mods and modShift) <> 0;
  StatusText := '';
  if (Mods and modCtrl) <> 0 then
    case Key of
      kHome:
        begin
          EditDocStart(Buffer, Extend);
          DamageEditor(Wm, Damage);
          Exit;
        end;
      kEnd:
        begin
          EditDocEnd(Buffer, Extend);
          DamageEditor(Wm, Damage);
          Exit;
        end;
    end;
  case Key of
    kLeft: EditLeft(Buffer, Extend);
    kRight: EditRight(Buffer, Extend);
    kUp: EditUp(Buffer, Extend, 1);
    kDown: EditDown(Buffer, Extend, 1);
    kHome: EditHome(Buffer, Extend);
    kEnd: EditEnd(Buffer, Extend);
    kPgUp:
      begin
        EditUp(Buffer, Extend, StatusRow - 1);
        TopLine := MaxI(0, TopLine - (StatusRow - 1));
      end;
    kPgDn:
      begin
        EditDown(Buffer, Extend, StatusRow - 1);
        TopLine := TopLine + (StatusRow - 1);
      end;
    kBackspace: EditBackspace(Buffer);
    kDel: EditDelete(Buffer);
    kEnter: EditType(Buffer, #10);
    kTab: EditType(Buffer, '  ');
  else
    S := KeyText(LayoutCur, Key, Mods);
    if S <> '' then
      EditType(Buffer, S)
    else
      Exit;
  end;
  DamageEditor(Wm, Damage);
end;

function ClickPosition(const W: TWindow; X, Y: LongInt): TEditPos;
var
  Col, Row: LongInt;
begin
  Col := (X - (W.X + 1)) div CellW - GutterCols;
  Row := (Y - (W.Y + TitleH)) div CellH;
  if Col < 0 then Col := 0;
  if Col >= TextCols then Col := TextCols - 1;
  Row := TopLine + Row;
  if Row < 0 then Row := 0;
  if Row >= EditLineCount(Buffer) then
    Row := EditLineCount(Buffer) - 1;
  Result := EditPosAtColumn(Buffer, Row, LeftColumn + Col);
end;

procedure EditorMouse(var Wm: TWm; Kind, X, Y: LongInt; var Damage: TRegion);
var
  I: LongInt;
  P: TEditPos;
begin
  I := WmFindApp(Wm, AppEditor);
  if (I < 0) or (PathDialogId <> 0) then Exit;
  if Kind = evMouseDown then
  begin
    if WmTopAt(Wm, X, Y) <> I then Exit;
    if (X < Wm.Win[I].X + 1 + GutterCols * CellW) or
       (Y < Wm.Win[I].Y + TitleH) or
       (Y >= Wm.Win[I].Y + TitleH + StatusRow * CellH) then Exit;
    P := ClickPosition(Wm.Win[I], X, Y);
    EditMoveTo(Buffer, P, False);
    Selecting := True;
    DamageEditor(Wm, Damage);
  end
  else if (Kind = evMouseMove) and Selecting then
  begin
    P := ClickPosition(Wm.Win[I], X, Y);
    EditMoveTo(Buffer, P, True);
    DamageEditor(Wm, Damage);
  end
  else if Kind = evMouseUp then
    Selecting := False;
end;

procedure EditorTake(var Wm: TWm; var Damage: TRegion);
var
  R, I: LongInt;
  Found: Boolean;
  P, ErrorText: string;
begin
  if PathDialogId = 0 then Exit;
  Found := False;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = PathDialogId then
      Found := True;
  if not Found then
  begin
    PathDialogId := 0;
    PathField := -1;
    PendingDialog := 0;
    Exit;
  end;
  R := DlgTakeResult(PathDialog);
  if R < 0 then Exit;
  P := DlgFieldText(PathDialog, PathField);
  WmCloseTop(Wm, Damage);
  PathDialogId := 0;
  PathField := -1;
  if R <> 1 then
  begin
    PendingDialog := 0;
    Exit;
  end;
  case PendingDialog of
    OpenDialog:
      EditorOpenFile(Wm, P, Damage);
    SaveDialog:
      begin
        if not Assigned(FileHandler) then
          ErrorText := 'Файловий host не підключений.'
        else
          ErrorText := FileHandler(efaSave, P, Buffer);
        if ErrorText = '' then
        begin
          CurrentPath := P;
          CurrentTitle := P;
          StatusText := 'Збережено.';
        end
        else
          StatusText := ErrorText;
        DamageEditor(Wm, Damage);
      end;
    FindDialog:
      begin
        LastFind := P;
        if (LastFind = '') or not EditFind(Buffer, LastFind, False, False) then
          StatusText := 'Текст не знайдено.'
        else
          StatusText := '';
        DamageEditor(Wm, Damage);
      end;
  end;
  PendingDialog := 0;
end;

function EditorText: string;
begin
  if Initialized then Result := EditGetText(Buffer) else Result := '';
end;

function EditorPath: string;
begin
  Result := CurrentPath;
end;

function EditorModified: Boolean;
begin
  Result := Initialized and EditModified(Buffer);
end;

end.
