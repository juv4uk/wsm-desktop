{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Віконний редактор Pascal для "Вишні" (ADR 0014, #1473).

  Вікно - звичайна поверхня vy_wm/vy_cells; текст і редагування - vy_editbuf.
  Тут немає процесу, протоколу, файлової системи ОС чи залежності від SysUtils.
  Host I/O під'єднується функцією EditorSetIOHandler, тому цей unit лишається
  придатним до freestanding-збірки разом з ядром UI.

  Підсвічування - малий незалежний лексер Pascal. Код FPC pscanner не копіюється:
  його інтерфейс тягне SysUtils/Classes/Types і не підходить для ядрового графа.
}
unit vy_editor;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_region, vy_wm, vy_events, vy_cells, vy_editbuf, vy_layout, vy_fpc_diag, vy_wm_menu, vy_wm_windows, vy_wm_core;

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
  EditorCmdRun = CmdAppBase + 13;
  EditorCmdBuildK = CmdAppBase + 20;     { "Кісточка -> Зібрати" }
  EditorCmdDiagram = CmdAppBase + 22;    { "Вигляд -> Діаграма Вірта" }
  EditorCmdRunK = CmdAppBase + 21;       { "Кісточка -> Зібрати й запустити" }
  EditorCmdSyntax = CmdAppBase + 23;     { "Кісточка -> Перевірити синтаксис" }
  { Більший файл під час набору не перевіряємо: розбір іде після кожної зміни. }
  EditorLiveCheckMax = 256 * 1024;
  EditorDiagMax = 64;
  EditorDiagPaneRows = 8;
  EditorDiagVisible = 5;

type
  PEditBuf = ^TEditBuf;
  TEditorIOKind = (eioNone, eioOpen, eioSave);
  TEditorIOHandler = procedure(var Wm: TWm; var Damage: TRegion);
  { Шлях для нового, ще не названого файла; '' - зберегти нікуди. }
  TEditorNewPath = function: string;
  { False: у Source є місце, якого перевірка не бере. Line і Column з одиниці,
    Column у байтах. }
  TEditorSyntaxCheck = function(const Source: string; var Line, Column: LongInt;
    var Message: string): Boolean;

{ Оголошує команди редактора наперед, щоб його клавіші не забрала інша програма. }
procedure EditorRegister;
procedure EditorSetIOHandler(Handler: TEditorIOHandler);
procedure EditorSetNewPath(Namer: TEditorNewPath);
procedure EditorSetSyntaxCheck(Check: TEditorSyntaxCheck);
{ Що перевірка каже про поточний буфер; False, якщо зауважень нема. }
function EditorSyntaxProblem(var Line, Column: LongInt; var Message: string): Boolean;
procedure EditorPump(var Wm: TWm; var Damage: TRegion);
function EditorTakeIORequest(var Kind: TEditorIOKind; var Path: string): Boolean;
function EditorBuffer: PEditBuf;
procedure EditorCompleteIO(var Wm: TWm; Kind: TEditorIOKind; const Path, ErrorText: string;
  var Damage: TRegion);

function EditorIsActive(const Wm: TWm): Boolean;
function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;

{ Чи можна закрити КОНКРЕТНЕ вікно Idx.

  Навіщо окремо від EditorCloseAllowed: та перевіряє лише АКТИВНЕ вікно,
  а хрестик і Диспетчер завдань закривають вікно, яке може бути
  перекритим або згорнутим. Перевірка мусить бути прив'язана до Idx. }
function EditorCloseAllowedFor(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
function EditorSupportsPath(const Path: string): Boolean;
function EditorTokenIsKeyword(const Token: string): Boolean;
function EditorRequestOpen(var Wm: TWm; const Path: string; var Damage: TRegion): Boolean;
procedure EditorRequestSave;
procedure EditorOpenMemory(var Wm: TWm; const Name, Content: string; var Damage: TRegion);
procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
function EditorHandleKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
procedure EditorMouseDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure EditorMouseMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure EditorMouseUp;
procedure EditorRefresh(var Wm: TWm; var Damage: TRegion);
function EditorTakeBuildRequest(var Path: string): Boolean;
{ True, якщо поточну збірку просили Кісточкою (хост запускає kistochka, не fpc). }
function EditorBuildUsesKistochka: Boolean;
function EditorTakeBuildCancel: Boolean;
procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorBuildOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
procedure EditorBuildFinished(ExitCode: LongInt; Cancelled: Boolean; var Wm: TWm; var Damage: TRegion);
{ "Запустити": спершу збирання, а після успіху хост забирає запит і запускає. }
function EditorTakeRunRequest(var SourcePath: string): Boolean;
function EditorTakeRunStop: Boolean;
procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean; var Wm: TWm; var Damage: TRegion);
function EditorRunIsBusy: Boolean;
function EditorRunOutputCount: LongInt;
function EditorRunOutputText(Index: LongInt): string;
{ Перший видимий зараз рядок виводу. }
function EditorRunOutputShown: string;
function EditorStatusText: string;
function EditorBuildIsBusy: Boolean;
function EditorDiagnosticCount: LongInt;
procedure EditorNavigateTo(const Path: string; Line, Column: LongInt;
  var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_text, vy_app, vy_wirth, vy_tail;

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
    Diagnostics: array[0..EditorDiagMax - 1] of TFpcDiagnostic;
    DiagnosticCount, SelectedDiagnostic: LongInt;
    BuildBusy, BuildAfterSave, BuildRequested, BuildCancelRequested: Boolean;
    BuildPath: string;
    BuildKistochka: Boolean;        { збирати Кісточкою, а не FPC }
    RunAfterBuild, RunRequested, RunBusy, RunStopRequested, ShowOutput: Boolean;
    RunPath: string;
    Output: TTail;          { вивід запущеної програми; тип з vy_tail }
    PendingGotoPath: string;
    PendingGotoLine, PendingGotoColumn: LongInt;
    { Вікно діаграми Вірта: власна сітка, бо панель діагностики
      типізована під TFpcDiagnostic і діаграму туди не покладеш. }
    DiagramGrid: TCellGrid;
    DiagramShown: Boolean;
    { Останній перевірений текст і відповідь на нього; LiveLine = 0 без зауважень. }
    LiveSource, LiveMessage: string;
    LiveLine, LiveColumn: LongInt;
  end;

var
  Session: TEditorSession;
  IOHandler: TEditorIOHandler = nil;
  NewPath: TEditorNewPath = nil;
  SyntaxCheck: TEditorSyntaxCheck = nil;

function Num(N: LongInt): string;
begin
  Str(N, Num);
end;

const
  PageUpAt = 15;   { відступ кнопок від правого краю, у клітинках }
  PageDnAt = 8;

function OutputHeader: string;
var
  First, Last, Old: LongInt;
begin
  Old := Session.Output.Total - Session.Output.Count;   { що вже не вмістилося }
  First := TailFirst(Session.Output, EditorDiagVisible);
  Last := First + EditorDiagVisible;
  if Last > Session.Output.Count then
    Last := Session.Output.Count;
  if Session.Output.Count <= EditorDiagVisible then
    OutputHeader := 'Вивід програми, рядків: ' + Num(Session.Output.Total)
  else
    OutputHeader := 'Вивід: ' + Num(Old + First + 1) + '-' + Num(Old + Last) + ' з ' + Num(Session.Output.Total);
end;


function LowerAscii(const S: string): string;
var
  I: LongInt;
begin
  LowerAscii := S;
  for I := 1 to Length(LowerAscii) do
    if LowerAscii[I] in ['A'..'Z'] then
      LowerAscii[I] := Chr(Ord(LowerAscii[I]) + 32);
end;

function IsWordByte(C: Char): Boolean;
begin
  IsWordByte := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']) or (Ord(C) >= $80);
end;

{ Зводить UTF-8 слово до нижнього регістру за кодовими точками. }
function LowerPascalToken(const S: string): string;
var
  Start, Pos, Cp: LongInt;
begin
  LowerPascalToken := S;
  Pos := 1;
  while Pos <= Length(LowerPascalToken) do
  begin
    Start := Pos;
    Cp := NextCodePoint(LowerPascalToken, Pos);
    if (Cp >= Ord('A')) and (Cp <= Ord('Z')) then
      LowerPascalToken[Start] := AnsiChar(Cp + 32)
    else if (Cp >= $0410) and (Cp <= $041F) then
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + $20)
    else if (Cp >= $0420) and (Cp <= $042F) then
    begin
      LowerPascalToken[Start] := AnsiChar(Ord(LowerPascalToken[Start]) + 1);
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) - $20);
    end
    else if (Cp >= $0400) and (Cp <= $040F) then
    begin
      LowerPascalToken[Start] := AnsiChar(Ord(LowerPascalToken[Start]) + 1);
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + $10);
    end
    else if Cp = $0490 then
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + 1);
  end;
end;
function EditorTokenIsKeyword(const Token: string): Boolean;
var
  W: string;
begin
  W := LowerPascalToken(Token);
  EditorTokenIsKeyword :=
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
    (W = 'xor') or
    { ALGO v2.0: українські лексеми з того самого словника, що й проєктор. }
    (W = 'та') or (W = 'масив') or (W = 'початок') or (W = 'випадок') or
    (W = 'константи') or (W = 'виконати') or (W = 'інакше') or (W = 'кінець') or
    (W = 'для') or (W = 'функція') or (W = 'якщо') or (W = 'не') or
    (W = 'із') or (W = 'або') or (W = 'процедура') or (W = 'програма') or
    (W = 'запис') or (W = 'повторювати') or (W = 'то') or (W = 'до') or
    (W = 'типи') or (W = 'покине') or (W = 'змінні') or (W = 'поки') or
    (W = 'мітки') or (W = 'рядки') or
    { Частини двослівних ALGO-лексем виділяються окремо. }
    (W = 'вниз') or (W = 'йти');
end;

function PathBase(const S: string): string;
var
  I: LongInt;
begin
  I := Length(S);
  while (I > 0) and (S[I] <> '/') do
    Dec(I);
  PathBase := Copy(S, I + 1, Length(S));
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
  EditorSupportsPath := (Ext = '.pas') or (Ext = '.pp') or (Ext = '.lpr') or
            (Ext = '.inc') or (Ext = '.p') or (Ext = '.txt') or (Ext = '.md');
end;

function WindowIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  { AppEditor=3 також використовується демонстраційним вікном "Про систему".
    Впізнаємо редактор за його власною поверхнею, а не лише за AppId. }
  for I := Wm.Count - 1 downto 0 do
    if (Wm.Win[I].AppId = AppEditor) and (Wm.Win[I].Kind = 6) and
       (Wm.Win[I].Grid = @Session.Grid) then
      Exit(I);
  WindowIndex := -1;
end;

{ Дії редактора оголошено в каркасі (ADR 0035): стрічка меню, клавіші й вуса з одного місця. }
procedure DeclareEditor;
const
  E = AppEditor;
begin
  if AppDeclared(E) or (AppAdopt('Листочок', E, 6) < 0) then
    Exit;
  AppCommand(E, 'editor.new', 'Файл', 'Новий', 'ctrl+n', EditorCmdNew);
  AppCommand(E, 'editor.open', 'Файл', 'Відкрити з Командера', 'ctrl+o', EditorCmdOpen);
  AppCommand(E, 'editor.save', 'Файл', 'Зберегти', 'ctrl+s', EditorCmdSave);
  AppCommand(E, 'editor.build', 'Файл', 'Зібрати', 'f9', EditorCmdBuild);
  AppCommand(E, 'editor.run', 'Файл', 'Запустити', 'ctrl+f9', EditorCmdRun);
  AppCommand(E, 'editor.stop', 'Файл', 'Зупинити', '', EditorCmdCancelBuild);
  AppCommand(E, 'editor.diagram', 'Вигляд', 'Діаграма Вірта', '', EditorCmdDiagram);
  AppCommand(E, 'editor.syntax', 'Кісточка', 'Перевірити синтаксис', '', EditorCmdSyntax);
  AppCommand(E, 'editor.kistochka-build', 'Кісточка', 'Зібрати Кісточкою', 'shift+f9', EditorCmdBuildK);
  AppCommand(E, 'editor.kistochka-run', 'Кісточка', 'Запустити Кісточкою', 'ctrl+shift+f9', EditorCmdRunK);
  AppCommand(E, 'editor.undo', 'Правка', 'Скасувати', 'ctrl+z', EditorCmdUndo);
  AppCommand(E, 'editor.redo', 'Правка', 'Повторити', 'ctrl+y', EditorCmdRedo);
  AppSeparator(E);
  AppCommand(E, 'editor.cut', 'Правка', 'Вирізати', 'ctrl+x', EditorCmdCut);
  AppCommand(E, 'editor.copy', 'Правка', 'Копіювати', 'ctrl+c', EditorCmdCopy);
  AppCommand(E, 'editor.paste', 'Правка', 'Вставити', 'ctrl+v', EditorCmdPaste);
  AppSeparator(E);
  AppCommand(E, 'editor.select-all', 'Правка', 'Виділити все', 'ctrl+a', EditorCmdSelectAll);
  AppCommand(E, 'editor.find', 'Правка', 'Знайти далі', 'ctrl+f', EditorCmdFindNext);
  AppWhisker(E, 'editor.copy');
  AppWhisker(E, 'editor.paste');
  AppWhisker(E, 'editor.cut');
  AppWhisker(E, 'editor.save');
  AppWhisker(E, 'editor.build');
end;

procedure BuildMenu(var Wm: TWm);
begin
  if Wm.Apps[AppEditor].MenuCount[0] > 0 then
    Exit;
  DeclareEditor;
  AppBuildMenu(Wm, AppEditor);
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
  if Rows < EditorDiagPaneRows + 5 then Rows := EditorDiagPaneRows + 5;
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
  if WmAddSurface(Wm, 2, MenuBarH + 4, @Session.Grid, 'Листочок', AppEditor) then
  begin
    I := Wm.Count - 1;
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    WmMenuSync(Wm, Damage);
  end
  else
    Session.Status := 'Немає місця для нового вікна';
end;

function EditorSourceRows: LongInt;
begin
  EditorSourceRows := Session.Grid.Rows - EditorDiagPaneRows - 1;
  if EditorSourceRows < 1 then EditorSourceRows := 1;
end;

procedure EditorApplyPendingGoto;
var
  LineNo, ColNo: LongInt;
begin
  if (Session.PendingGotoPath = '') or (Session.Path <> Session.PendingGotoPath) then Exit;
  LineNo := Session.PendingGotoLine - 1;
  if LineNo < 0 then LineNo := 0;
  if LineNo >= EditLineCount(Session.Buffer) then LineNo := EditLineCount(Session.Buffer) - 1;
  if LineNo < 0 then LineNo := 0;
  ColNo := Session.PendingGotoColumn - 1;
  if ColNo < 0 then ColNo := 0;
  EditMoveTo(Session.Buffer, EditPosAtColumn(Session.Buffer, LineNo, ColNo), False);
  Session.PendingGotoPath := '';
  Session.PendingGotoLine := 0;
  Session.PendingGotoColumn := 0;
end;

function EditorIsActive(const Wm: TWm): Boolean;
begin
  EditorIsActive := (WindowIndex(Wm) >= 0) and (KeyTop(Wm) = WindowIndex(Wm));
end;

function EditorCloseAllowedFor(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  EditorCloseAllowedFor := True;
  if (Idx >= 0) and (Idx = WindowIndex(Wm)) and EditModified(Session.Buffer) then
  begin
    Session.Status := 'Незбережені зміни - збережіть файл перед закриттям';
    EditorRefresh(Wm, Damage);
    EditorCloseAllowedFor := False;
  end;
end;

function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;
begin
  { Тонка обгортка: семантика та сама, що й була - перевіряємо верхнє
    вікно. Так шлях cmClose у vy_core не доводиться чіпати. }
  EditorCloseAllowed := EditorCloseAllowedFor(Wm, KeyTop(Wm), Damage);
end;

procedure PositionCompare(const A, B: TEditPos; var Before, Equal: Boolean);
begin
  Before := (A.Line < B.Line) or ((A.Line = B.Line) and (A.Col < B.Col));
  Equal := (A.Line = B.Line) and (A.Col = B.Col);
end;

procedure SelectionBounds(var A, B: TEditPos; var Has: Boolean);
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
  InSelection := Before;
end;

{ Колонка на екрані: буфер рахує байти, а клітинка це знак. }
function ScreenColumn(const P: TEditPos): LongInt;
var
  S: string;
  I, N: LongInt;
begin
  S := EditLineText(Session.Buffer, P.Line);
  N := 0;
  for I := 1 to EditColumn(Session.Buffer, P) do
    if (Ord(S[I]) and $C0) <> $80 then
      Inc(N);
  ScreenColumn := N;
end;

{ Місце під клітинкою Column: EditPosAtColumn приймає байти. }
function PosAtScreenColumn(Line, Column: LongInt): TEditPos;
var
  S: string;
  I: LongInt;
begin
  S := EditLineText(Session.Buffer, Line);
  I := 0;
  while (I < Length(S)) and (Column > 0) do
  begin
    Inc(I);
    while (I < Length(S)) and ((Ord(S[I + 1]) and $C0) = $80) do
      Inc(I);
    Dec(Column);
  end;
  PosAtScreenColumn := EditPosAtColumn(Session.Buffer, Line, I);
end;

procedure EditorEnsureVisible;
var
  Rows, Col: LongInt;
begin
  Rows := EditorSourceRows;
  if Rows < 1 then Rows := 1;
  if Session.Buffer.Cursor.Line < Session.TopLine then
    Session.TopLine := Session.Buffer.Cursor.Line
  else if Session.Buffer.Cursor.Line >= Session.TopLine + Rows then
    Session.TopLine := Session.Buffer.Cursor.Line - Rows + 1;
  Col := ScreenColumn(Session.Buffer.Cursor);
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
      Token := LowerPascalToken(Copy(S, Q, P - Q));
      if EditorTokenIsKeyword(Token) then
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

{ Стан пунктів меню береться з програми, а не вигадується (#1700): "Скасувати"
  сіре, коли скасовувати нічого, "Зупинити" - лише під час збирання. Без цього
  меню показує доступним те, що нічого не зробить. }
procedure EditorSyncActions;
var
  CanUndo, CanRedo, CanSave, Busy: Boolean;
begin
  if not AppDeclared(AppEditor) then
    Exit;
  CanUndo := Session.Buffer.OpCount > 0;
  CanRedo := Session.Buffer.RedoCount > 0;
  CanSave := EditModified(Session.Buffer);
  Busy := Session.BuildBusy;
  AppEnable(AppEditor, 'editor.undo', CanUndo, 'нічого скасовувати');
  AppEnable(AppEditor, 'editor.redo', CanRedo, 'нічого повторювати');
  AppEnable(AppEditor, 'editor.save', CanSave, 'немає незбережених змін');
  AppEnable(AppEditor, 'editor.build', not Busy, 'збирання вже йде');
  AppEnable(AppEditor, 'editor.stop', Busy, 'нічого зупиняти');
  AppEnable(AppEditor, 'editor.run', not Busy, 'збирання вже йде');
end;

{ Лише Pascal: для інших файлів перевірка нічого доброго не скаже. }
function SyntaxApplies: Boolean;
var
  P: LongInt;
  Ext: string;
begin
  if Session.Path = '' then
    Exit(True);
  P := Length(Session.Path);
  while (P > 0) and (Session.Path[P] <> '.') do
    Dec(P);
  Ext := LowerCase(Copy(Session.Path, P, Length(Session.Path)));
  SyntaxApplies := (Ext = '.pas') or (Ext = '.lpr') or (Ext = '.pp');
end;

procedure LiveCheck;
var
  Source: string;
  Line, Column: LongInt;
  Message: string;
begin
  Source := '';
  if (SyntaxCheck <> nil) and SyntaxApplies then
    Source := EditGetText(Session.Buffer);
  if (Source = '') or (Length(Source) > EditorLiveCheckMax) then
  begin
    Session.LiveSource := '';
    Session.LiveLine := 0;
    Exit;
  end;
  if Source = Session.LiveSource then
    Exit;
  Session.LiveSource := Source;
  if SyntaxCheck(Source, Line, Column, Message) then
    Session.LiveLine := 0
  else
  begin
    Session.LiveLine := Line;
    Session.LiveColumn := Column;
    Session.LiveMessage := Message;
  end;
end;

procedure EditorSetSyntaxCheck(Check: TEditorSyntaxCheck);
begin
  SyntaxCheck := Check;
  Session.LiveSource := '';
  Session.LiveLine := 0;
end;

function EditorSyntaxProblem(var Line, Column: LongInt; var Message: string): Boolean;
begin
  LiveCheck;
  Line := Session.LiveLine;
  Column := 0;
  Message := '';
  EditorSyntaxProblem := Line > 0;
  if EditorSyntaxProblem then
  begin
    Column := Session.LiveColumn;
    Message := Session.LiveMessage;
  end;
end;

{ Явна команда: курсор переходить туди, де Кісточка спіткнулася. }
procedure EditorGotoSyntaxProblem(var Wm: TWm; var Damage: TRegion);
var
  Line, Column: LongInt;
  Message: string;
begin
  if SyntaxCheck = nil then
    Session.Status := 'Кісточка не під''єднана'
  else if not SyntaxApplies then
    Session.Status := 'Кісточка перевіряє лише Pascal'
  else if Length(EditGetText(Session.Buffer)) > EditorLiveCheckMax then
    Session.Status := 'Кісточка: файл завеликий'
  else if EditorSyntaxProblem(Line, Column, Message) then
  begin
    Session.Status := 'Кісточка: ' + Message;
    EditMoveTo(Session.Buffer, EditPos(Line - 1, Column - 1), False);
    EditorEnsureVisible;
  end
  else
    Session.Status := 'Кісточка: синтаксис прийнято';
  EditorRefresh(Wm, Damage);
end;

procedure EditorRefresh(var Wm: TWm; var Damage: TRegion);
var
  I, Row, LineNo, CurCol, CurRow, Idx, InBlock: LongInt;
  SourceRows, PaneTop, VisibleCount, DiagIndex, First: LongInt;
  DiagText, LevelText: string;
  S, Header, Info: string;
  Win: LongInt;
  CursorLine, CursorByte: LongInt;
  C: TCell;
begin
  EnsureGrid(Wm);
  EditorEnsureVisible;
  LiveCheck;
  GridClear(Session.Grid);
  if SyntaxApplies then
    Header := 'Pascal'
  else
    Header := 'Текст';
  if Session.Path <> '' then
    Header := Header + ' - ' + PathBase(Session.Path);
  GridText(Session.Grid, 0, 0, FitTextCells(Header, Session.Grid.Cols), AttrBold);
  SourceRows := EditorSourceRows;
  InBlock := 0;
  for I := 0 to Session.TopLine - 1 do
    if I < EditLineCount(Session.Buffer) then
    begin
      S := EditLineText(Session.Buffer, I);
      ScanBlockState(S, InBlock);
    end;
  for Row := 1 to SourceRows do
  begin
    LineNo := Session.TopLine + Row - 1;
    if LineNo >= EditLineCount(Session.Buffer) then
      Break;
    if LineNo + 1 = Session.LiveLine then
      GridText(Session.Grid, 0, Row, Num(LineNo + 1), AttrInverse)
    else
      GridText(Session.Grid, 0, Row, Num(LineNo + 1), AttrDim);
    S := EditLineText(Session.Buffer, LineNo);
    DrawLexLine(Session.Grid, Row, LineNo, S, InBlock);
  end;
  { Стисла панель діагностик FPC; вибір повідомлення веде до рядка й стовпця. }
  PaneTop := SourceRows + 1;
  GridText(Session.Grid, 0, PaneTop, '────────────────────────────────', AttrDim);
  if Session.ShowOutput then
    GridText(Session.Grid, 0, PaneTop + 1,
      FitTextCells(OutputHeader, Session.Grid.Cols), AttrBold)
  else if (Session.DiagnosticCount = 0) and (Session.LiveLine > 0) then
    GridText(Session.Grid, 0, PaneTop + 1,
      FitTextCells('Кісточка, рядок ' + Num(Session.LiveLine) + ': ' + Session.LiveMessage,
        Session.Grid.Cols), AttrBold)
  else
    GridText(Session.Grid, 0, PaneTop + 1,
      FitTextCells('Збирання, діагностик: ' + Num(Session.DiagnosticCount),
        Session.Grid.Cols), AttrBold);
  if Session.ShowOutput then
  begin
    First := TailFirst(Session.Output, EditorDiagVisible);
    for I := 0 to EditorDiagVisible - 1 do
      GridText(Session.Grid, 0, PaneTop + 2 + I,
        FitTextCells(TailLine(Session.Output, First + I), Session.Grid.Cols), 0);
    if Session.Output.Count > EditorDiagVisible then
    begin
      GridText(Session.Grid, Session.Grid.Cols - PageUpAt, PaneTop + 1, '[вище]', AttrInverse);
      GridText(Session.Grid, Session.Grid.Cols - PageDnAt, PaneTop + 1, '[нижче]', AttrInverse);
    end;
    VisibleCount := 0;
  end
  else
  VisibleCount := Session.DiagnosticCount;
  if VisibleCount > EditorDiagVisible then VisibleCount := EditorDiagVisible;
  for I := 0 to EditorDiagVisible - 1 do
  begin
    Row := PaneTop + 2 + I;
    if I >= VisibleCount then Continue;
    DiagIndex := Session.DiagnosticCount - VisibleCount + I;
    case Session.Diagnostics[DiagIndex].Kind of
      fdkError: LevelText := 'ПОМИЛКА';
      fdkFatal: LevelText := 'FATAL';
      fdkWarning: LevelText := 'УВАГА';
      fdkNote: LevelText := 'НОТАТКА';
      fdkHint: LevelText := 'ПІДКАЗКА';
    end;
    DiagText := LevelText + ' ' + Num(Session.Diagnostics[DiagIndex].Line) + ':' +
      Num(Session.Diagnostics[DiagIndex].Column) + ' ' + Session.Diagnostics[DiagIndex].MessageText;
    if DiagIndex = Session.SelectedDiagnostic then
      GridText(Session.Grid, 0, Row, FitTextCells(DiagText, Session.Grid.Cols), AttrInverse)
    else if Session.Diagnostics[DiagIndex].Kind in [fdkError, fdkFatal] then
      GridText(Session.Grid, 0, Row, FitTextCells(DiagText, Session.Grid.Cols), AttrBold)
    else
      GridText(Session.Grid, 0, Row, FitTextCells(DiagText, Session.Grid.Cols), AttrDim);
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
  if Session.Status <> '' then
    Info := Session.Status + '  |  ' + Info;
  GridText(Session.Grid, 0, Session.Grid.Rows - 1, FitTextCells(Info, Session.Grid.Cols), 0);
  { Курсор - інверсна клітинка; якщо стоїть у кінці рядка, показуємо порожню клітинку. }
  CursorLine := Session.Buffer.Cursor.Line;
  CursorByte := Session.Buffer.Cursor.Col;
  if (CursorLine >= Session.TopLine) and (CursorLine < Session.TopLine + SourceRows) then
  begin
    CurRow := CursorLine - Session.TopLine + 1;
    CurCol := ScreenColumn(Session.Buffer.Cursor) - Session.LeftColumn + EditorGutter;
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
  EditorSyncActions;
end;

procedure EditorSetIOHandler(Handler: TEditorIOHandler);
begin
  IOHandler := Handler;
end;

procedure EditorSetNewPath(Namer: TEditorNewPath);
begin
  NewPath := Namer;
end;

procedure EditorRegister;
begin
  DeclareEditor;
end;

procedure EditorPump(var Wm: TWm; var Damage: TRegion);
begin
  if Assigned(IOHandler) then
    IOHandler(Wm, Damage);
end;

function EditorTakeBuildRequest(var Path: string): Boolean;
begin
  EditorTakeBuildRequest := Session.BuildRequested;
  Path := Session.BuildPath;
  Session.BuildRequested := False;
  if EditorTakeBuildRequest then Session.BuildPath := '';
end;

function EditorBuildUsesKistochka: Boolean;
begin
  EditorBuildUsesKistochka := Session.BuildKistochka;
end;

function EditorTakeBuildCancel: Boolean;
begin
  EditorTakeBuildCancel := Session.BuildCancelRequested;
  Session.BuildCancelRequested := False;
  { Скасувати можна ще до старту процесу: наприклад, поки F9 чекає автозбереження. }
  if EditorTakeBuildCancel and not Session.BuildBusy then
  begin
    Session.BuildRequested := False;
    Session.BuildAfterSave := False;
    Session.BuildPath := '';
  end;
end;

procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
begin
  Session.BuildBusy := True;
  Session.ShowOutput := False;
  Session.DiagnosticCount := 0;
  Session.SelectedDiagnostic := -1;
  if Session.BuildKistochka then
    Session.Status := 'Кісточка: збирання виконується'
  else
    Session.Status := 'FPC: збирання виконується';
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
var
  D: TFpcDiagnostic;
  I: LongInt;
begin
  if not FpcDiagnosticParseLine(Line, D) then Exit;
  if Session.DiagnosticCount = EditorDiagMax then
  begin
    for I := 1 to EditorDiagMax - 1 do
      Session.Diagnostics[I - 1] := Session.Diagnostics[I];
    Dec(Session.DiagnosticCount);
    if Session.SelectedDiagnostic >= 0 then Dec(Session.SelectedDiagnostic);
  end;
  Session.Diagnostics[Session.DiagnosticCount] := D;
  Inc(Session.DiagnosticCount);
  EditorRefresh(Wm, Damage);
end;

procedure EditorBuildFinished(ExitCode: LongInt; Cancelled: Boolean;
  var Wm: TWm; var Damage: TRegion);
begin
  Session.BuildBusy := False;
  if Cancelled then Session.Status := 'Збирання скасовано'
  else if ExitCode = 0 then Session.Status := 'Збирання завершено: успіх'
  else Session.Status := 'Збирання завершено з кодом ' + Num(ExitCode);
  if Session.RunAfterBuild and (ExitCode = 0) and not Cancelled then
  begin
    Session.RunPath := Session.Path;
    Session.RunRequested := True;
    Session.Status := 'Запускаю...';
  end;
  Session.RunAfterBuild := False;
  EditorRefresh(Wm, Damage);
end;

function EditorTakeRunRequest(var SourcePath: string): Boolean;
begin
  EditorTakeRunRequest := Session.RunRequested;
  SourcePath := Session.RunPath;
  Session.RunRequested := False;
end;

function EditorTakeRunStop: Boolean;
begin
  EditorTakeRunStop := Session.RunStopRequested;
  Session.RunStopRequested := False;
end;

procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
begin
  Session.RunBusy := True;
  Session.ShowOutput := True;
  TailClear(Session.Output);
  Session.Status := 'Програма працює';
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
begin
  TailAdd(Session.Output, Line);
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean;
  var Wm: TWm; var Damage: TRegion);
begin
  Session.RunBusy := False;
  if Stopped then Session.Status := 'Програму зупинено'
  else Session.Status := 'Програма завершилася з кодом ' + Num(ExitCode);
  EditorRefresh(Wm, Damage);
end;

function EditorRunIsBusy: Boolean;
begin
  EditorRunIsBusy := Session.RunBusy;
end;

function EditorRunOutputCount: LongInt;
begin
  EditorRunOutputCount := Session.Output.Total;
end;

function EditorRunOutputText(Index: LongInt): string;
begin
  EditorRunOutputText := TailLine(Session.Output, Index);
end;

function EditorRunOutputShown: string;
begin
  EditorRunOutputShown := TailLine(Session.Output, TailFirst(Session.Output, EditorDiagVisible));
end;

function EditorStatusText: string;
begin
  EditorStatusText := Session.Status;
end;

function EditorBuildIsBusy: Boolean;
begin
  EditorBuildIsBusy := Session.BuildBusy;
end;

function EditorDiagnosticCount: LongInt;
begin
  EditorDiagnosticCount := Session.DiagnosticCount;
end;

procedure EditorNavigateTo(const Path: string; Line, Column: LongInt;
  var Wm: TWm; var Damage: TRegion);
var
  Target: string;
begin
  Target := Path;
  if Target = '' then Target := Session.Path;
  if Target = '' then Exit;
  if Target <> Session.Path then
  begin
    if EditModified(Session.Buffer) then
    begin
      Session.Status := 'Спершу збережіть змінений файл';
      EditorRefresh(Wm, Damage);
      Exit;
    end;
    Session.PendingGotoPath := Target;
    Session.PendingGotoLine := Line;
    Session.PendingGotoColumn := Column;
    if not EditorRequestOpen(Wm, Target, Damage) then
    begin
      Session.PendingGotoPath := '';
      Session.PendingGotoLine := 0;
      Session.PendingGotoColumn := 0;
    end;
    Exit;
  end;
  Session.PendingGotoPath := Target;
  Session.PendingGotoLine := Line;
  Session.PendingGotoColumn := Column;
  EditorApplyPendingGoto;
  EditorEnsureVisible;
  Session.Status := '';
  EditorRefresh(Wm, Damage);
end;

function EditorTakeIORequest(var Kind: TEditorIOKind; var Path: string): Boolean;
begin
  EditorTakeIORequest := Session.IORequested;
  Kind := Session.IOKind;
  Path := Session.IOPath;
  if EditorTakeIORequest then
    Session.IORequested := False;
end;

function EditorBuffer: PEditBuf;
begin
  EditorBuffer := @Session.Buffer;
end;

procedure EditorCompleteIO(var Wm: TWm; Kind: TEditorIOKind; const Path, ErrorText: string;
  var Damage: TRegion);
begin
  if ErrorText <> '' then
    Session.Status := ErrorText
  else
  begin
    if Kind = eioOpen then
    begin
      Session.Path := Path;
      Session.TopLine := 0;
      Session.LeftColumn := 0;
      Session.Status := 'Файл відкрито';
      EditorApplyPendingGoto;
    end
    else if Kind = eioSave then
      Session.Status := 'Збережено';
  end;
  if (Kind = eioOpen) and (ErrorText <> '') then
  begin
    Session.PendingGotoPath := '';
    Session.PendingGotoLine := 0;
    Session.PendingGotoColumn := 0;
  end;
  if (Kind = eioSave) and Session.BuildAfterSave then
  begin
    Session.BuildAfterSave := False;
    if ErrorText = '' then
    begin
      Session.BuildPath := Path;
      Session.BuildRequested := True;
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
  EditorRequestOpen := EditorSupportsPath(Path);
  if not EditorRequestOpen then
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
  Session.Status := 'Відкриваю файл...';
  EditorRefresh(Wm, Damage);
  EditorRequestOpen := True;
end;

procedure EditorRequestSave;
begin
  if (Session.Path = '') and Assigned(NewPath) then
    Session.Path := NewPath();
  if Session.Path = '' then
  begin
    Session.Status := 'Файл ще не має шляху: відкрийте його з Командера';
    Exit;
  end;
  QueueIO(eioSave, Session.Path);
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

{ Слово під курсором: літери, цифри й підкреслення. }
function EditorWordAtCursor: string;
var
  LineText, Word: string;
  LineNo, Col, I, First, Last, Count: LongInt;
begin
  EditorWordAtCursor := '';
  Count := EditLineCount(Session.Buffer);
  LineNo := Session.Buffer.Cursor.Line;
  if (Count < 1) or (LineNo < 1) or (LineNo > Count) then
    Exit;
  LineText := EditLineText(Session.Buffer, LineNo);
  if LineText = '' then
    Exit;
  Col := Session.Buffer.Cursor.Col;
  if Col < 1 then
    Col := 1;
  if Col > Length(LineText) then
    Col := Length(LineText);
  First := Col;
  while (First > 1) and (LineText[First - 1] > ' ') do
    Dec(First);
  Last := Col;
  while (Last < Length(LineText)) and (LineText[Last + 1] > ' ') do
    Inc(Last);
  Word := '';
  for I := First to Last do
    if (LineText[I] >= 'A') or (LineText[I] = '_') or (LineText[I] >= 'a') then
      Word := Word + LineText[I];
  EditorWordAtCursor := Word;
end;

{ Показує діаграму Вірта для слова під курсором в окремому вікні.
  Панель діагностики не годиться: вона типізована під TFpcDiagnostic. }
procedure EditorShowDiagram(var Wm: TWm; var Damage: TRegion);
var
  Word, Rule, Diagram: string;
  Table: TWirthTable;
  Lines: array[0..2] of string;
  I, Row, Limit: LongInt;
begin
  Word := EditorWordAtCursor;
  if Word = '' then
  begin
    Session.Status := 'Поставте курсор на слово мови';
    Exit;
  end;
  Rule := WirthRuleForKeyword(Word);
  if Rule = '' then
  begin
    Session.Status := '"' + Word + '" не має діаграми';
    Exit;
  end;
  WirthInit(Table);
  Diagram := WirthFind(Table, Rule);
  if Diagram = '' then
  begin
    Session.Status := 'Діаграми для "' + Rule + '" немає';
    Exit;
  end;
  Lines[0] := Word + ' -> ' + Rule;
  Lines[1] := WirthRuleText(Rule, '');
  Lines[2] := Diagram;
  if not Session.DiagramShown then
  begin
    GridInit(Session.DiagramGrid, 78, 12);
    Session.DiagramShown := True;
    WmAddSurface(Wm, 6, 6, @Session.DiagramGrid, 'Діаграма Вірта', AppEditor);
  end;
  GridClear(Session.DiagramGrid);
  Limit := Session.DiagramGrid.Rows;
  if Limit > 3 then
    Limit := 3;
  for I := 0 to Limit - 1 do
  begin
    Row := I;
    if Lines[I] = '' then
      Continue;
    if I = 0 then
      GridText(Session.DiagramGrid, 0, Row, FitTextCells(Lines[I], Session.DiagramGrid.Cols), AttrBold)
    else
      GridText(Session.DiagramGrid, 0, Row, FitTextCells(Lines[I], Session.DiagramGrid.Cols), AttrDim);
  end;
  Session.Status := 'Діаграма: ' + Rule;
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
    EditorCmdSyntax:
      EditorGotoSyntaxProblem(Wm, Damage);
    EditorCmdDiagram:
      EditorShowDiagram(Wm, Damage);
    EditorCmdSave: EditorRequestSave;
    EditorCmdBuild, EditorCmdRun, EditorCmdBuildK, EditorCmdRunK:
      if Session.BuildBusy or Session.BuildAfterSave or Session.BuildRequested then
        Session.Status := 'Збирання вже виконується'
      else if Session.RunBusy or Session.RunRequested then
        Session.Status := 'Спершу зупиніть програму'
      else if Session.Path = '' then
        Session.Status := 'Спершу збережіть файл'
      else if EditModified(Session.Buffer) then
      begin
        Session.BuildKistochka := (Cmd = EditorCmdBuildK) or (Cmd = EditorCmdRunK);
        Session.RunAfterBuild := (Cmd = EditorCmdRun) or (Cmd = EditorCmdRunK);
        Session.BuildAfterSave := True;
        QueueIO(eioSave, Session.Path);
        Session.Status := 'Зберігаю перед збиранням...';
      end
      else
      begin
        Session.BuildKistochka := (Cmd = EditorCmdBuildK) or (Cmd = EditorCmdRunK);
        Session.RunAfterBuild := (Cmd = EditorCmdRun) or (Cmd = EditorCmdRunK);
        Session.BuildPath := Session.Path;
        Session.BuildRequested := True;
        if Session.BuildKistochka then
          Session.Status := 'Готую збирання Кісточкою...'
        else
          Session.Status := 'Готую запуск FPC...';
      end;
    EditorCmdCancelBuild:
      if Session.RunBusy or Session.RunRequested then
      begin
        Session.RunStopRequested := True;
        Session.RunRequested := False;
      end
      else if Session.BuildBusy or Session.BuildAfterSave or Session.BuildRequested then
      begin
        Session.BuildCancelRequested := True;
        Session.RunAfterBuild := False;
        if not Session.BuildBusy then Session.Status := 'Скасування запиту на збирання...';
      end
      else Session.Status := 'Збирання не виконується';
    { EditUndo/EditRedo повертають False, коли робити нічого. Результат
      раніше відкидався, і Ctrl+Z на порожній історії давав повну тишу.
      Сусідні команди в цьому ж case статус пишуть - тепер і ці. }
    EditorCmdUndo:
      if EditUndo(Session.Buffer) then
        Session.Status := 'Скасовано'
      else
        Session.Status := 'Скасовувати нічого';
    EditorCmdRedo:
      if EditRedo(Session.Buffer) then
        Session.Status := 'Повторено'
      else
        Session.Status := 'Повторювати нічого';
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

procedure ScrollOutput(var Wm: TWm; Delta: LongInt; var Damage: TRegion);
begin
  TailScroll(Session.Output, Delta, EditorDiagVisible);
  EditorRefresh(Wm, Damage);
end;

function EditorHandleKey(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  Extend: Boolean;
  Ch: string;
begin
  EditorHandleKey := False;
  if not EditorIsActive(Wm) then
    Exit;
  Extend := (Mods and modShift) <> 0;
  if Session.ShowOutput and ((Mods and modCtrl) <> 0) and ((Key = kPgUp) or (Key = kPgDn)) then
  begin
    if Key = kPgUp then
      ScrollOutput(Wm, EditorDiagVisible, Damage)
    else
      ScrollOutput(Wm, -EditorDiagVisible, Damage);
    Exit(True);
  end;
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
    EditorHandleKey := True;
  end
  else
    case Key of
      kLeft: EditLeft(Session.Buffer, Extend);
      kRight: EditRight(Session.Buffer, Extend);
      kUp: EditUp(Session.Buffer, Extend, 1);
      kDown: EditDown(Session.Buffer, Extend, 1);
      kHome: EditHome(Session.Buffer, Extend);
      kEnd: EditEnd(Session.Buffer, Extend);
      kPgUp: EditUp(Session.Buffer, Extend, EditorSourceRows);
      kPgDn: EditDown(Session.Buffer, Extend, EditorSourceRows);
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
  EditorHandleKey := True;
  Session.Status := '';
  EditorEnsureVisible;
  EditorRefresh(Wm, Damage);
end;

function EditorPoint(const Wm: TWm; X, Y: LongInt; var P: TEditPos): Boolean;
var
  I, Col, Row, Line, TextCol: LongInt;
begin
  EditorPoint := False;
  I := WindowIndex(Wm);
  if (I < 0) or (Wm.Win[I].Kind <> 6) then
    Exit;
  Col := (X - (Wm.Win[I].X + 1)) div CellW;
  Row := (Y - (Wm.Win[I].Y + TitleH)) div CellH;
  if (Col < EditorGutter) or (Col >= Session.Grid.Cols) or (Row < 1) or
     (Row > EditorSourceRows) then
    Exit;
  Line := Session.TopLine + Row - 1;
  if (Line < 0) or (Line >= EditLineCount(Session.Buffer)) then
    Exit;
  TextCol := Session.LeftColumn + Col - EditorGutter;
  P := PosAtScreenColumn(Line, TextCol);
  EditorPoint := True;
end;

procedure EditorMouseDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  P: TEditPos;
  I, Col, Row, PaneTop, VisibleCount, DiagIndex: LongInt;
  D: TFpcDiagnostic;
begin
  if not EditorIsActive(Wm) then
    Exit;
  I := WindowIndex(Wm);
  Row := (Y - (Wm.Win[I].Y + TitleH)) div CellH;
  PaneTop := EditorSourceRows + 1;
  if Session.ShowOutput then
  begin
    { у панелі виводу клацають лише кнопки гортання }
    Col := (X - (Wm.Win[I].X + 1)) div CellW;
    if Row = PaneTop + 1 then
    begin
      if (Col >= Session.Grid.Cols - PageUpAt) and (Col < Session.Grid.Cols - PageUpAt + 6) then
        ScrollOutput(Wm, EditorDiagVisible, Damage)
      else if (Col >= Session.Grid.Cols - PageDnAt) and (Col < Session.Grid.Cols - PageDnAt + 7) then
        ScrollOutput(Wm, -EditorDiagVisible, Damage);
    end;
    if Row >= PaneTop then
      Exit;
  end;
  VisibleCount := Session.DiagnosticCount;
  if VisibleCount > EditorDiagVisible then VisibleCount := EditorDiagVisible;
  if (VisibleCount > 0) and (Row >= PaneTop + 2) and
     (Row < PaneTop + 2 + VisibleCount) then
  begin
    DiagIndex := Session.DiagnosticCount - VisibleCount + Row - (PaneTop + 2);
    if (DiagIndex >= 0) and (DiagIndex < Session.DiagnosticCount) then
    begin
      Session.SelectedDiagnostic := DiagIndex;
      D := Session.Diagnostics[DiagIndex];
      EditorNavigateTo(D.FileName, D.Line, D.Column, Wm, Damage);
      EditorRefresh(Wm, Damage);
    end;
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

{ Гачок для менеджера вікон. Він не може імпортувати цей юніт (цикл),
  тому рішення передається покажчиком на функцію. }
function EditorCloseGuard(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  EditorCloseGuard := EditorCloseAllowedFor(Wm, Idx, Damage);
end;

initialization
  WmSetCloseGuard(@EditorCloseGuard);

end.
