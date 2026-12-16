{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Віконний редактор Pascal для «Вишні» (ADR 0014, #1473).

  Вікно — звичайна поверхня vy_wm/vy_cells; текст і редагування — vy_editbuf.
  Тут немає процесу, протоколу, файлової системи ОС чи залежності від SysUtils.
  Host I/O під'єднується функцією EditorSetIOHandler, тому цей unit лишається
  придатним до freestanding-збірки разом з ядром UI.

  Підсвічування — малий незалежний лексер Pascal. Код FPC pscanner не копіюється:
  його інтерфейс тягне SysUtils/Classes/Types і не підходить для ядрового графа.
}
unit vy_editor;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_events, vy_cells, vy_editbuf, vy_layout, vy_fpc_output;

const
  AppEditor = 3;
  EditorGutter = 5;
  EditorCmdNew = CmdAppBase + 1;
  EditorCmdOpen = CmdAppBase + 2;
  EditorCmdSave = CmdAppBase + 3;
  EditorCmdUndo = CmdAppBase + 4;
  EditorCmdRedo = CmdAppBase + 5;
  EditorCmdCut = CmdAppBase + 6;
  EditorCmdCopy = CmdAppBase + 7;
  EditorCmdPaste = CmdAppBase + 8;
  EditorCmdSelectAll = CmdAppBase + 9;
  EditorCmdFindNext = CmdAppBase + 10;
  EditorCmdBuild = CmdAppBase + 11;
  EditorCmdCancelBuild = CmdAppBase + 12;
  EditorBuildDiagMax = 64;
  EditorBuildDiagRows = 4;

type
  PEditBuf = ^TEditBuf;
  TEditorIOKind = (eioNone, eioOpen, eioSave, eioBuild, eioCancelBuild);
  TEditorIOHandler = procedure(var Wm: TWm; var Damage: TRegion);

procedure EditorSetIOHandler(Handler: TEditorIOHandler);
procedure EditorPump(var Wm: TWm; var Damage: TRegion);
function EditorTakeIORequest(out Kind: TEditorIOKind; out Path: string): Boolean;
function EditorBuffer: PEditBuf;
procedure EditorCompleteIO(var Wm: TWm; Kind: TEditorIOKind; const Path, ErrorText: string;
  var Damage: TRegion);

function EditorIsActive(const Wm: TWm): Boolean;
function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;
function EditorSupportsPath(const Path: string): Boolean;
function EditorRequestOpen(var Wm: TWm; const Path: string; var Damage: TRegion): Boolean;
procedure EditorRequestSave;
procedure EditorRequestBuild;
function EditorTakeBuildCancel: Boolean;
procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorBuildOutput(var Wm: TWm; const Line: string; var Damage: TRegion);
procedure EditorBuildDiagnostic(var Wm: TWm; const Item: TFpcDiagnostic; var Damage: TRegion);
procedure EditorBuildFinished(var Wm: TWm; ExitCode: LongInt; Cancelled: Boolean;
  const ErrorText: string; var Damage: TRegion);
procedure EditorOpenMemory(var Wm: TWm; const Name, Content: string; var Damage: TRegion);
procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
function EditorHandleKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
procedure EditorMouseDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure EditorMouseMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure EditorMouseUp;
procedure EditorRefresh(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_text;

type
  TEditorSession = record
    Buffer: TEditBuf;
    Grid: TCellGrid;
    Path: string;
    Status: string;
    Clipboard: string;
    FindText: string;
    TopLine, LeftColumn: LongInt;
    Selecting, Ready: Boolean;
    IORequested: Boolean;
    IOKind: TEditorIOKind;
    IOPath: string;
    BuildAfterSave: Boolean;
    BuildActive, BuildCancelRequested: Boolean;
    Diagnostics: array[0..EditorBuildDiagMax - 1] of TFpcDiagnostic;
    DiagnosticCount, DiagnosticDropped: LongInt;
    PendingJump: Boolean;
    PendingJumpPath: string;
    PendingJumpLine, PendingJumpColumn: LongInt;
  end;

var
  Session: TEditorSession;
  IOHandler: TEditorIOHandler = nil;

function Num(N: LongInt): string;
begin
  Str(N, Result);
end;

function LowerAscii(const S: string): string;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] in ['A'..'Z'] then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

function IsWordByte(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']) or (Ord(C) >= $80);
end;

function PascalKeyword(const S: string): Boolean;
var
  W: string;
begin
  W := LowerAscii(S);
  Result :=
    (W = 'absolute') or (W = 'abstract') or (W = 'and') or (W = 'array') or
    (W = 'as') or (W = 'asm') or (W = 'begin') or (W = 'case') or
    (W = 'class') or (W = 'const') or (W = 'constructor') or (W = 'destructor') or
    (W = 'dispinterface') or (W = 'div') or (W = 'do') or (W = 'downto') or
    (W = 'else') or (W = 'end') or (W = 'except') or (W = 'exports') or
    (W = 'external') or (W = 'file') or (W = 'finalization') or (W = 'finally') or
    (W = 'for') or (W = 'function') or (W = 'goto') or (W = 'if') or
    (W = 'implementation') or (W = 'in') or (W = 'inherited') or (W = 'initialization') or
    (W = 'inline') or (W = 'interface') or (W = 'is') or (W = 'label') or
    (W = 'library') or (W = 'mod') or (W = 'nil') or (W = 'not') or
    (W = 'object') or (W = 'of') or (W = 'on') or (W = 'operator') or
    (W = 'or') or (W = 'out') or (W = 'packed') or (W = 'procedure') or
    (W = 'program') or (W = 'property') or (W = 'raise') or (W = 'record') or
    (W = 'repeat') or (W = 'resourcestring') or (W = 'set') or (W = 'shl') or
    (W = 'shr') or (W = 'then') or (W = 'threadvar') or (W = 'to') or
    (W = 'try') or (W = 'type') or (W = 'unit') or (W = 'until') or
    (W = 'uses') or (W = 'var') or (W = 'while') or (W = 'with') or
    (W = 'xor');
end;

function PathBase(const S: string): string;
var
  I: LongInt;
begin
  I := Length(S);
  while (I > 0) and (S[I] <> '/') do
    Dec(I);
  Result := Copy(S, I + 1, Length(S));
end;

function EditorSupportsPath(const Path: string): Boolean;
var
  P: LongInt;
  Ext: string;
begin
  P := Length(Path);
  while (P > 0) and (Path[P] <> '.') and (Path[P] <> '/') do
    Dec(P);
  Ext := LowerAscii(Copy(Path, P, Length(Path)));
  Result := (Ext = '.pas') or (Ext = '.pp') or (Ext = '.lpr') or
            (Ext = '.inc') or (Ext = '.p');
end;

function WindowIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  { AppEditor=3 також використовується демонстраційним вікном «Про систему».
    Впізнаємо редактор за його власною поверхнею, а не лише за AppId. }
  for I := Wm.Count - 1 downto 0 do
    if (Wm.Win[I].AppId = AppEditor) and (Wm.Win[I].Kind = 6) and
       (Wm.Win[I].Grid = @Session.Grid) then
      Exit(I);
  Result := -1;
end;

procedure BuildMenu(var Wm: TWm);
begin
  if Wm.Apps[AppEditor].MenuCount[0] > 0 then
    Exit;
  WmAppSetName(Wm, AppEditor, 'Редактор Pascal');
  WmAppSetMenuName(Wm, AppEditor, 0, 'Файл');
  WmAppAddItem(Wm, AppEditor, 0, 'Новий', 'Ctrl+N', EditorCmdNew);
  WmAppAddItem(Wm, AppEditor, 0, 'Відкрити з Командера', 'Ctrl+O', EditorCmdOpen);
  WmAppAddItem(Wm, AppEditor, 0, 'Зберегти', 'Ctrl+S', EditorCmdSave);
  WmAppAddItem(Wm, AppEditor, 0, 'Зібрати FPC', '', EditorCmdBuild);
  WmAppAddItem(Wm, AppEditor, 0, 'Перервати збірку', '', EditorCmdCancelBuild);
  WmAppAddItem(Wm, AppEditor, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, AppEditor, 0, 'Закрити вікно', 'Alt+F4', cmClose);
  WmAppSetMenuName(Wm, AppEditor, 1, 'Правка');
  WmAppAddItem(Wm, AppEditor, 1, 'Скасувати', 'Ctrl+Z', EditorCmdUndo);
  WmAppAddItem(Wm, AppEditor, 1, 'Повторити', 'Ctrl+Y', EditorCmdRedo);
  WmAppAddItem(Wm, AppEditor, 1, '-', '', MiSeparator);
  WmAppAddItem(Wm, AppEditor, 1, 'Вирізати', 'Ctrl+X', EditorCmdCut);
  WmAppAddItem(Wm, AppEditor, 1, 'Копіювати', 'Ctrl+C', EditorCmdCopy);
  WmAppAddItem(Wm, AppEditor, 1, 'Вставити', 'Ctrl+V', EditorCmdPaste);
  WmAppAddItem(Wm, AppEditor, 1, '-', '', MiSeparator);
  WmAppAddItem(Wm, AppEditor, 1, 'Виділити все', 'Ctrl+A', EditorCmdSelectAll);
  WmAppAddItem(Wm, AppEditor, 1, 'Знайти далі', 'Ctrl+F', EditorCmdFindNext);
end;

procedure EnsureGrid(const Wm: TWm);
var
  Cols, Rows: LongInt;
begin
  Cols := Wm.ScreenW div CellW;
  if Cols > GridColsMax then Cols := GridColsMax;
  if Cols < 20 then Cols := 20;
  Rows := (Wm.ScreenH - MenuBarH - TitleH - 2) div CellH;
  if Rows > GridRowsMax then Rows := GridRowsMax;
  if Rows < 8 then Rows := 8;
  if (Session.Grid.Cols <> Cols) or (Session.Grid.Rows <> Rows) then
    GridInit(Session.Grid, Cols, Rows);
end;

procedure EnsureWindow(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  EnsureGrid(Wm);
  BuildMenu(Wm);
  I := WindowIndex(Wm);
  if I >= 0 then
  begin
    WmRaiseApp(Wm, AppEditor, Damage);
    Exit;
  end;
  if WmAddSurface(Wm, 2, MenuBarH + 4, @Session.Grid, 'Редактор Pascal', AppEditor) then
  begin
    I := Wm.Count - 1;
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    WmMenuSync(Wm, Damage);
  end
  else
    Session.Status := 'Немає місця для нового вікна';
end;

function EditorIsActive(const Wm: TWm): Boolean;
begin
  Result := (WindowIndex(Wm) >= 0) and (ActiveTop(Wm) = WindowIndex(Wm));
end;

function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;
begin
  Result := True;
  if EditorIsActive(Wm) and EditModified(Session.Buffer) then
  begin
    Session.Status := 'Незбережені зміни — збережіть файл перед закриттям';
    EditorRefresh(Wm, Damage);
    Result := False;
  end;
end;

procedure PositionCompare(const A, B: TEditPos; out Before, Equal: Boolean);
begin
  Before := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
  Equal := (A.Line = B.Line) and (A.Col = B.Col);
end;

procedure SelectionBounds(out A, B: TEditPos; out Has: Boolean);
var
  Before, Equal: Boolean;
begin
  PositionCompare(Session.Buffer.Anchor, Session.Buffer.Cursor, Before, Equal);
  Has := not Equal;
  if Before then
  begin
    A := Session.Buffer.Anchor;
    B := Session.Buffer.Cursor;
  end
  else
  begin
    A := Session.Buffer.Cursor;
    B := Session.Buffer.Anchor;
  end;
end;

function InSelection(Line, Col: LongInt): Boolean;
var
  A, B, P: TEditPos;
  Has, Before, Equal: Boolean;
begin
  SelectionBounds(A, B, Has);
  if not Has then
    Exit(False);
  P := EditPos(Line, Col);
  PositionCompare(P, A, Before, Equal);
  if Before or Equal then
    Exit(False);
  PositionCompare(P, B, Before, Equal);
  Result := Before;
end;

function EditorDiagnosticRows: LongInt;
begin
  Result := Session.DiagnosticCount;
  if Result > EditorBuildDiagRows then Result := EditorBuildDiagRows;
end;

function EditorSourceRows: LongInt;
begin
  Result := Session.Grid.Rows - 2 - EditorDiagnosticRows;
  if Result < 1 then Result := 1;
end;

procedure EditorEnsureVisible;
var
  Rows, Col: LongInt;
begin
  Rows := EditorSourceRows;
  if Session.Buffer.Cursor.Line < Session.TopLine then
    Session.TopLine := Session.Buffer.Cursor.Line
  else if Session.Buffer.Cursor.Line >= Session.TopLine + Rows then
    Session.TopLine := Session.Buffer.Cursor.Line - Rows + 1;
  Col := EditColumn(Session.Buffer, Session.Buffer.Cursor);
  if Col < Session.LeftColumn then
    Session.LeftColumn := Col
  else if Col >= Session.LeftColumn + Session.Grid.Cols - EditorGutter then
    Session.LeftColumn := Col - (Session.Grid.Cols - EditorGutter) + 1;
  if Session.TopLine < 0 then Session.TopLine := 0;
  if Session.LeftColumn < 0 then Session.LeftColumn := 0;
end;

procedure DrawLexLine(var G: TCellGrid; Row, LineNo: LongInt; const S: string;
  var InBlock: LongInt);
var
  P, Q, Col, CP, Attr, CellAttr, StartByte, EndByte, VisibleCol: LongInt;
  Token: string;
  IsString: Boolean;
  Selected: Boolean;
begin
  P := 1;
  Col := 0;
  while P <= Length(S) do
  begin
    StartByte := P - 1;
    Attr := 0;
    Q := P;
    if InBlock <> 0 then
    begin
      Attr := AttrDim;
      if (InBlock = 1) and (S[P] = '}') then
      begin
        Inc(P);
        InBlock := 0;
        Q := P;
      end
      else if (InBlock = 2) and (P < Length(S)) and (S[P] = '*') and (S[P + 1] = ')') then
      begin
        Inc(P, 2);
        InBlock := 0;
        Q := P;
      end
      else
      begin
        CP := NextCodePoint(S, P);
        Q := P;
      end;
    end
    else if (S[P] = '/') and (P < Length(S)) and (S[P + 1] = '/') then
    begin
      Attr := AttrDim;
      CP := NextCodePoint(S, P);
      CP := NextCodePoint(S, P);
      while P <= Length(S) do
        CP := NextCodePoint(S, P);
      Q := P;
    end
    else if S[P] = '{' then
    begin
      Attr := AttrDim;
      InBlock := 1;
      Inc(P);
      Q := P;
    end
    else if (S[P] = '(') and (P < Length(S)) and (S[P + 1] = '*') then
    begin
      Attr := AttrDim;
      InBlock := 2;
      Inc(P, 2);
      Q := P;
    end
    else if S[P] = '''' then
    begin
      Attr := AttrUnderline;
      IsString := True;
      while (P <= Length(S)) and IsString do
      begin
        if S[P] = '''' then
        begin
          Inc(P);
          if (P <= Length(S)) and (S[P] = '''') then
            Inc(P)
          else
            IsString := False;
        end
        else
          CP := NextCodePoint(S, P);
      end;
      Q := P;
    end
    else if IsWordByte(S[P]) and not (S[P] in ['0'..'9']) then
    begin
      while (P <= Length(S)) and IsWordByte(S[P]) do
        Inc(P);
      Token := LowerAscii(Copy(S, Q, P - Q));
      if PascalKeyword(Token) then
        Attr := AttrInverse;
      Q := P;
    end
    else
    begin
      CP := NextCodePoint(S, P);
      Q := P;
    end;

    P := Q;
    { Усі символи токена малюються з тим самим атрибутом. }
    EndByte := P - 1;
    while StartByte < EndByte do
    begin
      Q := StartByte + 1;
      CP := NextCodePoint(S, Q);
      VisibleCol := Col - Session.LeftColumn;
      if (VisibleCol >= 0) and (VisibleCol < G.Cols - EditorGutter) then
      begin
        Selected := InSelection(LineNo, StartByte);
        CellAttr := Attr;
        if Selected then CellAttr := CellAttr or AttrInverse;
        GridPut(G, EditorGutter + VisibleCol, Row, CP, CellAttr);
      end;
      Inc(Col);
      StartByte := Q - 1;
    end;
  end;
end;

procedure ScanBlockState(const S: string; var State: LongInt);
var
  P: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    if State = 1 then
    begin
      if S[P] = '}' then
        State := 0;
      Inc(P);
    end
    else if State = 2 then
    begin
      if (P < Length(S)) and (S[P] = '*') and (S[P + 1] = ')') then
      begin
        State := 0;
        Inc(P, 2);
      end
      else
        Inc(P);
    end
    else if (S[P] = '/') and (P < Length(S)) and (S[P + 1] = '/') then
      Break
    else if S[P] = '{' then
    begin
      State := 1;
      Inc(P);
    end
    else if (S[P] = '(') and (P < Length(S)) and (S[P + 1] = '*') then
    begin
      State := 2;
      Inc(P, 2);
    end
    else if S[P] = '''' then
    begin
      Inc(P);
      while P <= Length(S) do
        if S[P] = '''' then
        begin
          Inc(P);
          if (P <= Length(S)) and (S[P] = '''') then
            Inc(P)
          else
            Break;
        end
        else
          Inc(P);
    end
    else
      NextCodePoint(S, P);
  end;
end;

procedure EditorRefresh(var Wm: TWm; var Damage: TRegion);
var
  I, Row, LineNo, CurCol, CurRow, Idx, InBlock: LongInt;
  SourceRows, DiagRows, FirstDiag, DIndex: LongInt;
  S, Header, Info: string;
  Win: LongInt;
  CursorLine, CursorByte: LongInt;
  C: TCell;
  Diag: TFpcDiagnostic;
  DiagAttr: LongInt;
begin
  EnsureGrid(Wm);
  EditorEnsureVisible;
  GridClear(Session.Grid);
  Header := 'Pascal';
  if Session.Path <> '' then
    Header := Header + ' — ' + PathBase(Session.Path);
  if Session.BuildActive then
    Header := Header + '  [FPC…]';
  GridText(Session.Grid, 0, 0, FitText(Header, Session.Grid.Cols * CellW), AttrBold);
  InBlock := 0;
  for I := 0 to Session.TopLine - 1 do
    if I < EditLineCount(Session.Buffer) then
    begin
      S := EditLineText(Session.Buffer, I);
      ScanBlockState(S, InBlock);
    end;
  SourceRows := EditorSourceRows;
  for Row := 1 to SourceRows do
  begin
    LineNo := Session.TopLine + Row - 1;
    if LineNo >= EditLineCount(Session.Buffer) then
      Break;
    GridText(Session.Grid, 0, Row, Num(LineNo + 1), AttrDim);
    S := EditLineText(Session.Buffer, LineNo);
    DrawLexLine(Session.Grid, Row, LineNo, S, InBlock);
  end;

  { Діагностики займають нижню смугу того самого вікна; рядок можна клацнути. }
  DiagRows := EditorDiagnosticRows;
  FirstDiag := Session.DiagnosticCount - DiagRows;
  for Row := 0 to DiagRows - 1 do
  begin
    DIndex := FirstDiag + Row;
    Diag := Session.Diagnostics[DIndex];
    S := PathBase(Diag.Path) + '(' + Num(Diag.Line) + ',' + Num(Diag.Column) + ') ' +
      FpcSeverityText(Diag.Severity) + ': ' + Diag.MessageText;
    case Diag.Severity of
      fpcFatal, fpcError: DiagAttr := AttrInverse;
      fpcWarning: DiagAttr := AttrUnderline;
      fpcHint: DiagAttr := AttrDim;
    else
      DiagAttr := 0;
    end;
    GridText(Session.Grid, 0, SourceRows + Row + 1,
      FitText(S, Session.Grid.Cols * CellW), DiagAttr);
  end;

  Info := '';
  if Session.Path <> '' then
    Info := PathBase(Session.Path)
  else
    Info := 'Новий файл';
  Info := Info + '  ' + Num(Session.Buffer.Cursor.Line + 1) + ':' +
    Num(EditColumn(Session.Buffer, Session.Buffer.Cursor) + 1);
  if EditModified(Session.Buffer) then
    Info := Info + '  *';
  if EditHasBadUtf8(Session.Buffer) then
    Info := Info + '  UTF-8: є зіпсовані байти';
  if Session.Status <> '' then
    Info := Session.Status + '  |  ' + Info;
  GridText(Session.Grid, 0, Session.Grid.Rows - 1, FitText(Info, Session.Grid.Cols * CellW), AttrDim);

  { Курсор у вихідному коді, не в панелі діагностик. }
  CursorLine := Session.Buffer.Cursor.Line;
  CursorByte := Session.Buffer.Cursor.Col;
  if (CursorLine >= Session.TopLine) and
     (CursorLine < Session.TopLine + SourceRows) then
  begin
    CurRow := CursorLine - Session.TopLine + 1;
    CurCol := EditColumn(Session.Buffer, Session.Buffer.Cursor) - Session.LeftColumn + EditorGutter;
    if (CurCol >= EditorGutter) and (CurCol < Session.Grid.Cols) then
    begin
      Idx := CurRow * GridColsMax + CurCol;
      C := Session.Grid.Cell[Idx];
      if (CursorByte >= Length(EditLineText(Session.Buffer, CursorLine))) then
        C.Ch := 32;
      C.Attr := C.Attr or AttrInverse;
      GridPut(Session.Grid, CurCol, CurRow, C.Ch, C.Attr);
    end;
  end;
  Win := WindowIndex(Wm);
  if Win >= 0 then
    RgnAddRect(Damage, WinExtent(Wm.Win[Win]));
end;

procedure EditorSetIOHandler(Handler: TEditorIOHandler);
begin
  IOHandler := Handler;
end;

procedure EditorPump(var Wm: TWm; var Damage: TRegion);
begin
  if Assigned(IOHandler) then
    IOHandler(Wm, Damage);
end;

function EditorTakeIORequest(out Kind: TEditorIOKind; out Path: string): Boolean;
begin
  Result := Session.IORequested;
  Kind := Session.IOKind;
  Path := Session.IOPath;
  if Result then
    Session.IORequested := False;
end;

function EditorBuffer: PEditBuf;
begin
  Result := @Session.Buffer;
end;

procedure QueueIO(Kind: TEditorIOKind; const Path: string); forward;

procedure EditorCompleteIO(var Wm: TWm; Kind: TEditorIOKind; const Path, ErrorText: string;
  var Damage: TRegion);
begin
  if ErrorText <> '' then
  begin
    Session.Status := ErrorText;
    if Kind = eioSave then
      Session.BuildAfterSave := False;
    if Kind = eioOpen then
      Session.PendingJump := False;
  end
  else
  begin
    if Kind = eioOpen then
    begin
      Session.Path := Path;
      Session.TopLine := 0;
      Session.LeftColumn := 0;
      Session.Status := 'Файл відкрито';
      if Session.PendingJump and (Session.PendingJumpPath = Path) then
      begin
        EditMoveTo(Session.Buffer,
          EditPosAtColumn(Session.Buffer, Session.PendingJumpLine - 1,
            Session.PendingJumpColumn - 1), False);
        Session.PendingJump := False;
      end;
    end
    else if Kind = eioSave then
    begin
      Session.Status := 'Збережено';
      if Session.BuildAfterSave then
      begin
        Session.BuildAfterSave := False;
        QueueIO(eioBuild, Path);
        Session.Status := 'Збережено; запускаю FPC…';
      end;
    end;
  end;
  EditorRefresh(Wm, Damage);
end;

procedure QueueIO(Kind: TEditorIOKind; const Path: string);
begin
  Session.IOKind := Kind;
  Session.IOPath := Path;
  Session.IORequested := True;
end;

function EditorRequestOpen(var Wm: TWm; const Path: string; var Damage: TRegion): Boolean;
begin
  Result := EditorSupportsPath(Path);
  if not Result then
    Exit;
  { Повторне відкриття активного файла лише піднімає його; не перечитує диск
    поверх незбереженого буфера. }
  if Session.Ready and (Session.Path = Path) then
  begin
    EnsureWindow(Wm, Damage);
    EditorRefresh(Wm, Damage);
    Exit(True);
  end;
  if EditModified(Session.Buffer) then
  begin
    Session.Status := 'Спершу збережіть змінений файл';
    EditorRefresh(Wm, Damage);
    Exit(False);
  end;
  if not Session.Ready then
  begin
    EditInit(Session.Buffer);
    Session.Ready := True;
  end;
  EnsureWindow(Wm, Damage);
  QueueIO(eioOpen, Path);
  Session.Status := 'Відкриваю файл…';
  EditorRefresh(Wm, Damage);
  Result := True;
end;

procedure EditorRequestSave;
begin
  if Session.Path = '' then
  begin
    Session.Status := 'Файл ще не має шляху: відкрийте його з Командера';
    Exit;
  end;
  QueueIO(eioSave, Session.Path);
end;

procedure EditorRequestBuild;
begin
  if Session.BuildActive then
  begin
    Session.Status := 'FPC уже виконує збірку';
    Exit;
  end;
  if Session.Path = '' then
  begin
    Session.Status := 'Спершу відкрийте Pascal-файл у Командері';
    Exit;
  end;
  if Session.IORequested then
  begin
    Session.Status := 'Завершіть поточну файлову операцію';
    Exit;
  end;
  if EditModified(Session.Buffer) then
  begin
    Session.BuildAfterSave := True;
    QueueIO(eioSave, Session.Path);
    Session.Status := 'Зберігаю файл перед збіркою…';
  end
  else
  begin
    QueueIO(eioBuild, Session.Path);
    Session.Status := 'Готую збірку FPC…';
  end;
end;

function EditorTakeBuildCancel: Boolean;
begin
  Result := Session.BuildCancelRequested;
  Session.BuildCancelRequested := False;
end;

procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
begin
  Session.BuildActive := True;
  Session.BuildCancelRequested := False;
  Session.DiagnosticCount := 0;
  Session.DiagnosticDropped := 0;
  Session.Status := 'Збірка FPC…';
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildDiagnostic(var Wm: TWm; const Item: TFpcDiagnostic; var Damage: TRegion);
var
  I: LongInt;
begin
  if Session.DiagnosticCount >= EditorBuildDiagMax then
  begin
    for I := 1 to EditorBuildDiagMax - 1 do
      Session.Diagnostics[I - 1] := Session.Diagnostics[I];
    Dec(Session.DiagnosticCount);
    Inc(Session.DiagnosticDropped);
  end;
  Session.Diagnostics[Session.DiagnosticCount] := Item;
  Inc(Session.DiagnosticCount);
  Session.Status := FpcSeverityText(Item.Severity) + ': ' + Item.MessageText;
  EditorEnsureVisible;
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildOutput(var Wm: TWm; const Line: string; var Damage: TRegion);
var
  Item: TFpcDiagnostic;
begin
  if FpcParseDiagnostic(Line, Item) then
    EditorBuildDiagnostic(Wm, Item, Damage);
end;

procedure EditorBuildFinished(var Wm: TWm; ExitCode: LongInt; Cancelled: Boolean;
  const ErrorText: string; var Damage: TRegion);
begin
  Session.BuildActive := False;
  Session.BuildCancelRequested := False;
  if ErrorText <> '' then
    Session.Status := ErrorText
  else if Cancelled then
    Session.Status := 'Збірку перервано'
  else if ExitCode = 0 then
    Session.Status := 'Збірка успішна'
  else
    Session.Status := 'FPC завершився з кодом ' + Num(ExitCode);
  if Session.DiagnosticDropped > 0 then
    Session.Status := Session.Status + ' (ще ' + Num(Session.DiagnosticDropped) + ')';
  EditorRefresh(Wm, Damage);
end;

procedure EditorOpenMemory(var Wm: TWm; const Name, Content: string; var Damage: TRegion);
begin
  EditSetText(Session.Buffer, Content);
  Session.Path := Name;
  Session.Status := '';
  Session.TopLine := 0;
  Session.LeftColumn := 0;
  Session.Ready := True;
  EnsureWindow(Wm, Damage);
  EditorRefresh(Wm, Damage);
end;

procedure EditorInsertText(const S: string);
begin
  EditInsert(Session.Buffer, S);
end;

procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
var
  Normal: LongInt;
begin
  Normal := Cmd;
  if Normal < CmdAppBase then
    Inc(Normal, CmdAppBase);
  case Normal of
    EditorCmdNew:
      if EditModified(Session.Buffer) then
        Session.Status := 'Спершу збережіть змінений файл'
      else
      begin
        EditInit(Session.Buffer);
        Session.Path := '';
        Session.Status := 'Новий файл';
        Session.TopLine := 0;
        Session.LeftColumn := 0;
        Session.Ready := True;
      end;
    EditorCmdOpen:
      Session.Status := 'Відкрийте Pascal-файл у Командері';
    EditorCmdSave: EditorRequestSave;
    EditorCmdBuild: EditorRequestBuild;
    EditorCmdCancelBuild:
      if Session.BuildActive then
      begin
        Session.BuildCancelRequested := True;
        Session.Status := 'Надсилаю запит на переривання FPC…';
      end
      else
        Session.Status := 'Збірка не виконується';
    EditorCmdUndo: EditUndo(Session.Buffer);
    EditorCmdRedo: EditRedo(Session.Buffer);
    EditorCmdCut:
      begin
        if EditHasSelection(Session.Buffer) then
        begin
          Session.Clipboard := EditSelectedText(Session.Buffer);
          EditBackspace(Session.Buffer);
        end;
      end;
    EditorCmdCopy:
      if EditHasSelection(Session.Buffer) then
        Session.Clipboard := EditSelectedText(Session.Buffer);
    EditorCmdPaste:
      if Session.Clipboard <> '' then
        EditInsert(Session.Buffer, Session.Clipboard);
    EditorCmdSelectAll: EditSelectAll(Session.Buffer);
    EditorCmdFindNext:
      begin
        if EditHasSelection(Session.Buffer) then
          Session.FindText := EditSelectedText(Session.Buffer);
        if Session.FindText = '' then
          Session.Status := 'Виділіть текст і натисніть Ctrl+F'
        else if not EditFind(Session.Buffer, Session.FindText, False, False) then
          Session.Status := 'Не знайдено: ' + Session.FindText;
      end;
  end;
  EditorEnsureVisible;
  EditorRefresh(Wm, Damage);
end;

function EditorHandleKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Extend: Boolean;
  Ch: string;
begin
  Result := False;
  if not EditorIsActive(Wm) then
    Exit;
  Extend := (Mods and modShift) <> 0;
  if (Mods and modCtrl) <> 0 then
  begin
    case Key of
      kLeft: EditWordLeft(Session.Buffer, Extend);
      kRight: EditWordRight(Session.Buffer, Extend);
      kHome: EditDocStart(Session.Buffer, Extend);
      kEnd: EditDocEnd(Session.Buffer, Extend);
    else
      Exit;
    end;
    Result := True;
  end
  else
    case Key of
      kLeft: EditLeft(Session.Buffer, Extend);
      kRight: EditRight(Session.Buffer, Extend);
      kUp: EditUp(Session.Buffer, Extend, 1);
      kDown: EditDown(Session.Buffer, Extend, 1);
      kHome: EditHome(Session.Buffer, Extend);
      kEnd: EditEnd(Session.Buffer, Extend);
      kPgUp: EditUp(Session.Buffer, Extend, Session.Grid.Rows - 2);
      kPgDn: EditDown(Session.Buffer, Extend, Session.Grid.Rows - 2);
      kBackspace: EditBackspace(Session.Buffer);
      kDel: EditDelete(Session.Buffer);
      kEnter: EditType(Session.Buffer, #10);
      kTab: EditType(Session.Buffer, '  ');
    else
      begin
        Ch := KeyText(LayoutCur, Key, Mods);
        if Ch = '' then
          Exit;
        EditType(Session.Buffer, Ch);
      end;
    end;
  Result := True;
  Session.Status := '';
  EditorEnsureVisible;
  EditorRefresh(Wm, Damage);
end;

function EditorPoint(const Wm: TWm; X, Y: LongInt; out P: TEditPos): Boolean;
var
  I, Col, Row, Line, TextCol: LongInt;
begin
  Result := False;
  I := WindowIndex(Wm);
  if (I < 0) or (Wm.Win[I].Kind <> 6) then
    Exit;
  Col := (X - (Wm.Win[I].X + 1)) div CellW;
  Row := (Y - (Wm.Win[I].Y + TitleH)) div CellH;
  if (Col < EditorGutter) or (Col >= Session.Grid.Cols) or (Row < 1) or
     (Row >= Session.Grid.Rows - 1) then
    Exit;
  Line := Session.TopLine + Row - 1;
  if (Line < 0) or (Line >= EditLineCount(Session.Buffer)) or
     (Row > EditorSourceRows) then
    Exit;
  TextCol := Session.LeftColumn + Col - EditorGutter;
  P := EditPosAtColumn(Session.Buffer, Line, TextCol);
  Result := True;
end;

function EditorDiagnosticAt(const Wm: TWm; X, Y: LongInt; out Index: LongInt): Boolean;
var
  I, Row, SourceRows, FirstDiag, DiagRows: LongInt;
begin
  Result := False;
  Index := -1;
  I := WindowIndex(Wm);
  if (I < 0) or (Wm.Win[I].Kind <> 6) then Exit;
  DiagRows := EditorDiagnosticRows;
  if DiagRows = 0 then Exit;
  Row := (Y - (Wm.Win[I].Y + TitleH)) div CellH;
  SourceRows := EditorSourceRows;
  if (Row < SourceRows + 1) or (Row >= SourceRows + 1 + DiagRows) then Exit;
  FirstDiag := Session.DiagnosticCount - DiagRows;
  Index := FirstDiag + Row - SourceRows - 1;
  Result := (Index >= 0) and (Index < Session.DiagnosticCount);
end;

procedure EditorJumpToDiagnostic(var Wm: TWm; Index: LongInt; var Damage: TRegion);
var
  D: TFpcDiagnostic;
begin
  if (Index < 0) or (Index >= Session.DiagnosticCount) then Exit;
  D := Session.Diagnostics[Index];
  if D.Path = Session.Path then
  begin
    EditMoveTo(Session.Buffer,
      EditPosAtColumn(Session.Buffer, D.Line - 1, D.Column - 1), False);
    Session.Status := 'Діагностика: ' + Num(D.Line) + ':' + Num(D.Column);
    EditorEnsureVisible;
    EditorRefresh(Wm, Damage);
    Exit;
  end;
  if EditModified(Session.Buffer) then
  begin
    Session.Status := 'Спершу збережіть поточний файл';
    EditorRefresh(Wm, Damage);
    Exit;
  end;
  Session.PendingJump := True;
  Session.PendingJumpPath := D.Path;
  Session.PendingJumpLine := D.Line;
  Session.PendingJumpColumn := D.Column;
  if not EditorRequestOpen(Wm, D.Path, Damage) then
  begin
    Session.PendingJump := False;
    Session.Status := 'Не вдалося відкрити файл із діагностики';
    EditorRefresh(Wm, Damage);
  end;
end;

procedure EditorMouseDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  P: TEditPos;
  DiagnosticIndex: LongInt;
begin
  if not EditorIsActive(Wm) then
    Exit;
  if EditorDiagnosticAt(Wm, X, Y, DiagnosticIndex) then
  begin
    Session.Selecting := False;
    EditorJumpToDiagnostic(Wm, DiagnosticIndex, Damage);
    Exit;
  end;
  if EditorPoint(Wm, X, Y, P) then
  begin
    EditMoveTo(Session.Buffer, P, False);
    Session.Selecting := True;
    Session.Status := '';
    EditorRefresh(Wm, Damage);
  end;
end;

procedure EditorMouseMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  P: TEditPos;
begin
  if Session.Selecting and EditorIsActive(Wm) and EditorPoint(Wm, X, Y, P) then
  begin
    EditMoveTo(Session.Buffer, P, True);
    EditorRefresh(Wm, Damage);
  end;
end;

procedure EditorMouseUp;
begin
  Session.Selecting := False;
end;

end.
