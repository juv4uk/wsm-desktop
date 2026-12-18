{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕конний редактор Pascal для "Вишн╕" (ADR 0014, #1473).

  В╕кно - звичайна поверхня vy_wm/vy_cells; текст ╕ редагування - vy_editbuf.
  Тут нема╓ процесу, протоколу, файлово╖ системи ОС чи залежност╕ в╕д SysUtils.
  Host I/O п╕д'╓дну╓ться функц╕╓ю EditorSetIOHandler, тому цей unit лиша╓ться
  придатним до freestanding-зб╕рки разом з ядром UI.

  П╕дсв╕чування - малий незалежний лексер Pascal. Код FPC pscanner не коп╕ю╓ться:
  його ╕нтерфейс тягне SysUtils/Classes/Types ╕ не п╕дходить для ядрового графа.
}
unit vy_editor;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_events, vy_cells, vy_editbuf, vy_layout, vy_fpc_diag;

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
  EditorCmdBuildK = CmdAppBase + 20;     { "К╕сточка -> З╕брати" }
  EditorCmdDiagram = CmdAppBase + 22;    { "Вигляд -> Д╕аграма В╕рта" }
  EditorCmdRunK = CmdAppBase + 21;       { "К╕сточка -> З╕брати й запустити" }
  EditorDiagMax = 64;
  EditorDiagPaneRows = 8;
  EditorDiagVisible = 5;

type
  PEditBuf = ^TEditBuf;
  TEditorIOKind = (eioNone, eioOpen, eioSave);
  TEditorIOHandler = procedure(var Wm: TWm; var Damage: TRegion);

procedure EditorSetIOHandler(Handler: TEditorIOHandler);
procedure EditorPump(var Wm: TWm; var Damage: TRegion);
function EditorTakeIORequest(out Kind: TEditorIOKind; out Path: string): Boolean;
function EditorBuffer: PEditBuf;
procedure EditorCompleteIO(var Wm: TWm; Kind: TEditorIOKind; const Path, ErrorText: string;
  var Damage: TRegion);

function EditorIsActive(const Wm: TWm): Boolean;
function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;

{ Чи можна закрити КОНКРЕТНЕ в╕кно Idx.

  Нав╕що окремо в╕д EditorCloseAllowed: та перев╕ря╓ лише АКТИВНЕ в╕кно,
  а хрестик ╕ Диспетчер завдань закривають в╕кно, яке може бути
  перекритим або згорнутим. Перев╕рка мусить бути прив'язана до Idx. }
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
function EditorTakeBuildRequest(out Path: string): Boolean;
{ True, якщо поточну зб╕рку просили К╕сточкою (хост запуска╓ kistochka, не fpc). }
function EditorBuildUsesKistochka: Boolean;
function EditorTakeBuildCancel: Boolean;
procedure EditorBuildStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorBuildOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
procedure EditorBuildFinished(ExitCode: LongInt; Cancelled: Boolean; var Wm: TWm; var Damage: TRegion);
{ "Запустити": спершу збирання, а п╕сля усп╕ху хост забира╓ запит ╕ запуска╓. }
function EditorTakeRunRequest(out SourcePath: string): Boolean;
function EditorTakeRunStop: Boolean;
procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean; var Wm: TWm; var Damage: TRegion);
function EditorRunIsBusy: Boolean;
function EditorRunOutputCount: LongInt;
function EditorRunOutputText(Index: LongInt): string;
function EditorStatusText: string;
function EditorBuildIsBusy: Boolean;
function EditorDiagnosticCount: LongInt;
procedure EditorNavigateTo(const Path: string; Line, Column: LongInt;
  var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_text, vy_app, vy_wirth;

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
    BuildKistochka: Boolean;        { збирати К╕сточкою, а не FPC }
    RunAfterBuild, RunRequested, RunBusy, RunStopRequested, ShowOutput: Boolean;
    RunPath: string;
    { Останн╕ рядки виводу програми: р╕вно ст╕льки, ск╕льки видно в панел╕. }
    Output: array[0..EditorDiagVisible - 1] of string;
    OutputCount, OutputTotal: LongInt;
    PendingGotoPath: string;
    PendingGotoLine, PendingGotoColumn: LongInt;
    { В╕кно д╕аграми В╕рта: власна с╕тка, бо панель д╕агностики
      тип╕зована п╕д TFpcDiagnostic ╕ д╕аграму туди не покладеш. }
    DiagramGrid: TCellGrid;
    DiagramShown: Boolean;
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

function LowerPascalToken(const S: string): string;
var
  I: LongInt;
  B1, B2: Byte;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    B1 := Ord(S[I]);
    if (B1 >= Ord('A')) and (B1 <= Ord('Z')) then
    begin
      Result := Result + AnsiChar(B1 + 32);
      Inc(I);
      Continue;
    end;

    if (I < Length(S)) and (B1 = $D0) then
    begin
      B2 := Ord(S[I + 1]);
      if (B2 >= $80) and (B2 <= $8F) then
      begin
        { U+0400..U+040F -> U+0450..U+045F. }
        Result := Result + AnsiChar($D1) + AnsiChar(B2 + $10);
        Inc(I, 2);
        Continue;
      end;
      if (B2 >= $90) and (B2 <= $9F) then
      begin
        { А..П -> а..п. }
        Result := Result + AnsiChar($D0) + AnsiChar(B2 + $20);
        Inc(I, 2);
        Continue;
      end;
      if (B2 >= $A0) and (B2 <= $AF) then
      begin
        { Р..Я -> р..я. }
        Result := Result + AnsiChar($D1) + AnsiChar(B2 - $20);
        Inc(I, 2);
        Continue;
      end;
    end;

    if (I < Length(S)) and (B1 = $D2) and (Ord(S[I + 1]) = $90) then
    begin
      { ╫ -> ╜. }
      Result := Result + AnsiChar($D2) + AnsiChar($91);
      Inc(I, 2);
      Continue;
    end;

    Result := Result + S[I];
    Inc(I);
  end;
end;

function EditorTokenIsKeyword(const Token: string): Boolean;
var
  W: string;
begin
  W := LowerPascalToken(Token);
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
    (W = 'xor') or
    { ALGO v2.0: укра╖нськ╕ лексеми з того самого словника, що й про╓ктор. }
    (W = #$D4#$C1'') or (W = #$CD#$C1#$D3#$C9#$D7'') or (W = #$D0#$CF#$DE#$C1#$D4#$CF#$CB'') or (W = #$D7#$C9#$D0#$C1#$C4#$CF#$CB'') or
    (W = #$CB#$CF#$CE#$D3#$D4#$C1#$CE#$D4#$C9'') or (W = #$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9'') or (W = #$A6#$CE#$C1#$CB#$DB#$C5'') or (W = #$CB#$A6#$CE#$C5#$C3#$D8'') or
    (W = #$C4#$CC#$D1'') or (W = #$C6#$D5#$CE#$CB#$C3#$A6#$D1'') or (W = #$D1#$CB#$DD#$CF'') or (W = #$CE#$C5'') or
    (W = #$A6#$DA'') or (W = #$C1#$C2#$CF'') or (W = #$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2#$C1'') or (W = #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'') or
    (W = #$DA#$C1#$D0#$C9#$D3'') or (W = #$D0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$D4#$C9'') or (W = #$D4#$CF'') or (W = #$C4#$CF'') or
    (W = #$D4#$C9#$D0#$C9'') or (W = #$D0#$CF#$CB#$C9#$CE#$C5'') or (W = #$DA#$CD#$A6#$CE#$CE#$A6'') or (W = #$D0#$CF#$CB#$C9'') or
    (W = #$CD#$A6#$D4#$CB#$C9'') or (W = #$D2#$D1#$C4#$CB#$C9'') or
    { Частини двосл╕вних ALGO-лексем вид╕ляються окремо. }
    (W = #$D7#$CE#$C9#$DA'') or (W = #$CA#$D4#$C9'');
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
  { AppEditor=3 також використову╓ться демонстрац╕йним в╕кном "Про систему".
    Вп╕зна╓мо редактор за його власною поверхнею, а не лише за AppId. }
  for I := Wm.Count - 1 downto 0 do
    if (Wm.Win[I].AppId = AppEditor) and (Wm.Win[I].Kind = 6) and
       (Wm.Win[I].Grid = @Session.Grid) then
      Exit(I);
  Result := -1;
end;

{ Д╕╖ редактора оголошено в каркас╕ (ADR 0035): стр╕чка меню, клав╕ш╕ й вуса з одного м╕сця. }
procedure DeclareEditor;
const
  E = AppEditor;
begin
  if AppDeclared(E) or (AppAdopt(#$EC#$C9#$D3#$D4#$CF#$DE#$CF#$CB'', E, 6) < 0) then
    Exit;
  AppCommand(E, 'editor.new', #$E6#$C1#$CA#$CC'', #$EE#$CF#$D7#$C9#$CA'', 'ctrl+n', EditorCmdNew);
  AppCommand(E, 'editor.open', #$E6#$C1#$CA#$CC'', #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$DA' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$C1'', 'ctrl+o', EditorCmdOpen);
  AppCommand(E, 'editor.save', #$E6#$C1#$CA#$CC'', #$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9'', 'ctrl+s', EditorCmdSave);
  AppCommand(E, 'editor.build', #$E6#$C1#$CA#$CC'', #$FA#$A6#$C2#$D2#$C1#$D4#$C9'', 'f9', EditorCmdBuild);
  AppCommand(E, 'editor.run', #$E6#$C1#$CA#$CC'', #$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'', 'ctrl+f9', EditorCmdRun);
  AppCommand(E, 'editor.stop', #$E6#$C1#$CA#$CC'', #$FA#$D5#$D0#$C9#$CE#$C9#$D4#$C9'', '', EditorCmdCancelBuild);
  AppCommand(E, 'editor.diagram', #$F7#$C9#$C7#$CC#$D1#$C4'', #$E4#$A6#$C1#$C7#$D2#$C1#$CD#$C1' '#$F7#$A6#$D2#$D4#$C1'', '', EditorCmdDiagram);
  AppCommand(E, 'editor.kistochka-build', #$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C1'', #$FA#$A6#$C2#$D2#$C1#$D4#$C9' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$CF#$C0'', 'shift+f9', EditorCmdBuildK);
  AppCommand(E, 'editor.kistochka-run', #$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C1'', #$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$CF#$C0'', 'ctrl+shift+f9', EditorCmdRunK);
  AppCommand(E, 'editor.undo', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', 'ctrl+z', EditorCmdUndo);
  AppCommand(E, 'editor.redo', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F0#$CF#$D7#$D4#$CF#$D2#$C9#$D4#$C9'', 'ctrl+y', EditorCmdRedo);
  AppSeparator(E);
  AppCommand(E, 'editor.cut', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F7#$C9#$D2#$A6#$DA#$C1#$D4#$C9'', 'ctrl+x', EditorCmdCut);
  AppCommand(E, 'editor.copy', #$F0#$D2#$C1#$D7#$CB#$C1'', #$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'', 'ctrl+c', EditorCmdCopy);
  AppCommand(E, 'editor.paste', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F7#$D3#$D4#$C1#$D7#$C9#$D4#$C9'', 'ctrl+v', EditorCmdPaste);
  AppSeparator(E);
  AppCommand(E, 'editor.select-all', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F7#$C9#$C4#$A6#$CC#$C9#$D4#$C9' '#$D7#$D3#$C5'', 'ctrl+a', EditorCmdSelectAll);
  AppCommand(E, 'editor.find', #$F0#$D2#$C1#$D7#$CB#$C1'', #$FA#$CE#$C1#$CA#$D4#$C9' '#$C4#$C1#$CC#$A6'', 'ctrl+f', EditorCmdFindNext);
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
  if WmAddSurface(Wm, 2, MenuBarH + 4, @Session.Grid, #$EC#$C9#$D3#$D4#$CF#$DE#$CF#$CB'', AppEditor) then
  begin
    I := Wm.Count - 1;
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    WmMenuSync(Wm, Damage);
  end
  else
    Session.Status := #$EE#$C5#$CD#$C1#$A4' '#$CD#$A6#$D3#$C3#$D1' '#$C4#$CC#$D1' '#$CE#$CF#$D7#$CF#$C7#$CF' '#$D7#$A6#$CB#$CE#$C1'';
end;

function EditorSourceRows: LongInt;
begin
  Result := Session.Grid.Rows - EditorDiagPaneRows - 1;
  if Result < 1 then Result := 1;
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
  Result := (WindowIndex(Wm) >= 0) and (KeyTop(Wm) = WindowIndex(Wm));
end;

function EditorCloseAllowedFor(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  Result := True;
  if (Idx >= 0) and (Idx = WindowIndex(Wm)) and EditModified(Session.Buffer) then
  begin
    Session.Status := #$EE#$C5#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$A6' '#$DA#$CD#$A6#$CE#$C9' - '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$C6#$C1#$CA#$CC' '#$D0#$C5#$D2#$C5#$C4' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1#$CD'';
    EditorRefresh(Wm, Damage);
    Result := False;
  end;
end;

function EditorCloseAllowed(var Wm: TWm; var Damage: TRegion): Boolean;
begin
  { Тонка обгортка: семантика та сама, що й була - перев╕ря╓мо верхн╓
    в╕кно. Так шлях cmClose у vy_core не доводиться ч╕пати. }
  Result := EditorCloseAllowedFor(Wm, KeyTop(Wm), Damage);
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
    { Ус╕ символи токена малюються з тим самим атрибутом. }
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

{ Стан пункт╕в меню береться з програми, а не вигаду╓ться (#1700): "Скасувати"
  с╕ре, коли скасовувати н╕чого, "Зупинити" - лише п╕д час збирання. Без цього
  меню показу╓ доступним те, що н╕чого не зробить. }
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
  AppEnable(AppEditor, 'editor.undo', CanUndo, #$CE#$A6#$DE#$CF#$C7#$CF' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$D7#$C1#$D4#$C9'');
  AppEnable(AppEditor, 'editor.redo', CanRedo, #$CE#$A6#$DE#$CF#$C7#$CF' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$D4#$C9'');
  AppEnable(AppEditor, 'editor.save', CanSave, #$CE#$C5#$CD#$C1#$A4' '#$CE#$C5#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$C8' '#$DA#$CD#$A6#$CE'');
  AppEnable(AppEditor, 'editor.build', not Busy, #$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D7#$D6#$C5' '#$CA#$C4#$C5'');
  AppEnable(AppEditor, 'editor.stop', Busy, #$CE#$A6#$DE#$CF#$C7#$CF' '#$DA#$D5#$D0#$C9#$CE#$D1#$D4#$C9'');
  AppEnable(AppEditor, 'editor.run', not Busy, #$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D7#$D6#$C5' '#$CA#$C4#$C5'');
end;

procedure EditorRefresh(var Wm: TWm; var Damage: TRegion);
var
  I, Row, LineNo, Col, CurCol, CurRow, Idx, InBlock: LongInt;
  SourceRows, PaneTop, VisibleCount, DiagIndex: LongInt;
  DiagText, LevelText: string;
  S, Header, Info: string;
  Win: LongInt;
  CursorLine, CursorByte: LongInt;
  C: TCell;
begin
  EnsureGrid(Wm);
  EditorEnsureVisible;
  GridClear(Session.Grid);
  Header := 'Pascal';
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
    GridText(Session.Grid, 0, Row, Num(LineNo + 1), AttrDim);
    S := EditLineText(Session.Buffer, LineNo);
    DrawLexLine(Session.Grid, Row, LineNo, S, InBlock);
  end;
  { Стисла панель д╕агностик FPC; виб╕р пов╕домлення веде до рядка й стовпця. }
  PaneTop := SourceRows + 1;
  GridText(Session.Grid, 0, PaneTop, #$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80#$80'', AttrDim);
  if Session.ShowOutput then
    GridText(Session.Grid, 0, PaneTop + 1,
      FitTextCells(#$F7#$C9#$D7#$A6#$C4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9', '#$D2#$D1#$C4#$CB#$A6#$D7': ' + Num(Session.OutputTotal),
        Session.Grid.Cols), AttrBold)
  else
    GridText(Session.Grid, 0, PaneTop + 1,
      FitTextCells(#$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1', '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB': ' + Num(Session.DiagnosticCount),
        Session.Grid.Cols), AttrBold);
  if Session.ShowOutput then
  begin
    for I := 0 to Session.OutputCount - 1 do
      GridText(Session.Grid, 0, PaneTop + 2 + I,
        FitTextCells(Session.Output[I], Session.Grid.Cols), 0);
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
      fdkError: LevelText := #$F0#$EF#$ED#$E9#$EC#$EB#$E1'';
      fdkFatal: LevelText := 'FATAL';
      fdkWarning: LevelText := #$F5#$F7#$E1#$E7#$E1'';
      fdkNote: LevelText := #$EE#$EF#$F4#$E1#$F4#$EB#$E1'';
      fdkHint: LevelText := #$F0#$B6#$E4#$EB#$E1#$FA#$EB#$E1'';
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
    Info := #$EE#$CF#$D7#$C9#$CA' '#$C6#$C1#$CA#$CC'';
  Info := Info + '  ' + Num(Session.Buffer.Cursor.Line + 1) + ':' +
    Num(EditColumn(Session.Buffer, Session.Buffer.Cursor) + 1);
  if EditModified(Session.Buffer) then
    Info := Info + '  *';
  if Session.Status <> '' then
    Info := Session.Status + '  |  ' + Info;
  GridText(Session.Grid, 0, Session.Grid.Rows - 1, FitTextCells(Info, Session.Grid.Cols), 0);
  { Курсор - ╕нверсна кл╕тинка; якщо сто╖ть у к╕нц╕ рядка, показу╓мо порожню кл╕тинку. }
  CursorLine := Session.Buffer.Cursor.Line;
  CursorByte := Session.Buffer.Cursor.Col;
  if (CursorLine >= Session.TopLine) and (CursorLine < Session.TopLine + SourceRows) then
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
  EditorSyncActions;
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

function EditorTakeBuildRequest(out Path: string): Boolean;
begin
  Result := Session.BuildRequested;
  Path := Session.BuildPath;
  Session.BuildRequested := False;
  if Result then Session.BuildPath := '';
end;

function EditorBuildUsesKistochka: Boolean;
begin
  Result := Session.BuildKistochka;
end;

function EditorTakeBuildCancel: Boolean;
begin
  Result := Session.BuildCancelRequested;
  Session.BuildCancelRequested := False;
  { Скасувати можна ще до старту процесу: наприклад, поки F9 чека╓ автозбереження. }
  if Result and not Session.BuildBusy then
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
    Session.Status := #$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C1': '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1''
  else
    Session.Status := 'FPC: '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'';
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
  if Cancelled then Session.Status := #$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D3#$CB#$C1#$D3#$CF#$D7#$C1#$CE#$CF''
  else if ExitCode = 0 then Session.Status := #$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF': '#$D5#$D3#$D0#$A6#$C8''
  else Session.Status := #$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF' '#$DA' '#$CB#$CF#$C4#$CF#$CD' ' + Num(ExitCode);
  if Session.RunAfterBuild and (ExitCode = 0) and not Cancelled then
  begin
    Session.RunPath := Session.Path;
    Session.RunRequested := True;
    Session.Status := #$FA#$C1#$D0#$D5#$D3#$CB#$C1#$C0'...';
  end;
  Session.RunAfterBuild := False;
  EditorRefresh(Wm, Damage);
end;

function EditorTakeRunRequest(out SourcePath: string): Boolean;
begin
  Result := Session.RunRequested;
  SourcePath := Session.RunPath;
  Session.RunRequested := False;
end;

function EditorTakeRunStop: Boolean;
begin
  Result := Session.RunStopRequested;
  Session.RunStopRequested := False;
end;

procedure EditorRunStarted(var Wm: TWm; var Damage: TRegion);
begin
  Session.RunBusy := True;
  Session.ShowOutput := True;
  Session.OutputCount := 0;
  Session.OutputTotal := 0;
  Session.Status := #$F0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D0#$D2#$C1#$C3#$C0#$A4'';
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunOutputLine(const Line: string; var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  if Session.OutputCount = EditorDiagVisible then
  begin
    for I := 1 to EditorDiagVisible - 1 do
      Session.Output[I - 1] := Session.Output[I];
    Dec(Session.OutputCount);
  end;
  Session.Output[Session.OutputCount] := Line;
  Inc(Session.OutputCount);
  Inc(Session.OutputTotal);
  EditorRefresh(Wm, Damage);
end;

procedure EditorRunFinished(ExitCode: LongInt; Stopped: Boolean;
  var Wm: TWm; var Damage: TRegion);
begin
  Session.RunBusy := False;
  if Stopped then Session.Status := #$F0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CF''
  else Session.Status := #$F0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C9#$CC#$C1#$D3#$D1' '#$DA' '#$CB#$CF#$C4#$CF#$CD' ' + Num(ExitCode);
  EditorRefresh(Wm, Damage);
end;

function EditorRunIsBusy: Boolean;
begin
  Result := Session.RunBusy;
end;

function EditorRunOutputCount: LongInt;
begin
  Result := Session.OutputTotal;
end;

function EditorRunOutputText(Index: LongInt): string;
begin
  if (Index < 0) or (Index >= Session.OutputCount) then
    Exit('');
  Result := Session.Output[Index];
end;

function EditorStatusText: string;
begin
  Result := Session.Status;
end;

function EditorBuildIsBusy: Boolean;
begin
  Result := Session.BuildBusy;
end;

function EditorDiagnosticCount: LongInt;
begin
  Result := Session.DiagnosticCount;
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
      Session.Status := #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC'';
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
      Session.Status := #$E6#$C1#$CA#$CC' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'';
      EditorApplyPendingGoto;
    end
    else if Kind = eioSave then
      Session.Status := #$FA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'';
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
  Result := EditorSupportsPath(Path);
  if not Result then
    Exit;
  { Повторне в╕дкриття активного файла лише п╕дн╕ма╓ його; не перечиту╓ диск
    поверх незбереженого буфера. }
  if Session.Ready and (Session.Path = Path) then
  begin
    EnsureWindow(Wm, Damage);
    EditorRefresh(Wm, Damage);
    Exit(True);
  end;
  if EditModified(Session.Buffer) then
  begin
    Session.Status := #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC'';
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
  Session.Status := #$F7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$C0' '#$C6#$C1#$CA#$CC'...';
  EditorRefresh(Wm, Damage);
  Result := True;
end;

procedure EditorRequestSave;
begin
  if Session.Path = '' then
  begin
    Session.Status := #$E6#$C1#$CA#$CC' '#$DD#$C5' '#$CE#$C5' '#$CD#$C1#$A4' '#$DB#$CC#$D1#$C8#$D5': '#$D7#$A6#$C4#$CB#$D2#$C9#$CA#$D4#$C5' '#$CA#$CF#$C7#$CF' '#$DA' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$C1'';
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

{ Слово п╕д курсором: л╕тери, цифри й п╕дкреслення. }
function EditorWordAtCursor: string;
var
  LineText, Word: string;
  LineNo, Col, I, First, Last, Count: LongInt;
begin
  Result := '';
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
  Result := Word;
end;

{ Показу╓ д╕аграму В╕рта для слова п╕д курсором в окремому в╕кн╕.
  Панель д╕агностики не годиться: вона тип╕зована п╕д TFpcDiagnostic. }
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
    Session.Status := #$F0#$CF#$D3#$D4#$C1#$D7#$D4#$C5' '#$CB#$D5#$D2#$D3#$CF#$D2' '#$CE#$C1' '#$D3#$CC#$CF#$D7#$CF' '#$CD#$CF#$D7#$C9'';
    Exit;
  end;
  Rule := WirthRuleForKeyword(Word);
  if Rule = '' then
  begin
    Session.Status := '"' + Word + '" '#$CE#$C5' '#$CD#$C1#$A4' '#$C4#$A6#$C1#$C7#$D2#$C1#$CD#$C9'';
    Exit;
  end;
  WirthInit(Table);
  Diagram := WirthFind(Table, Rule);
  if Diagram = '' then
  begin
    Session.Status := #$E4#$A6#$C1#$C7#$D2#$C1#$CD#$C9' '#$C4#$CC#$D1' "' + Rule + '" '#$CE#$C5#$CD#$C1#$A4'';
    Exit;
  end;
  Lines[0] := Word + ' -> ' + Rule;
  Lines[1] := WirthRuleText(Rule, '');
  Lines[2] := Diagram;
  if not Session.DiagramShown then
  begin
    GridInit(Session.DiagramGrid, 78, 12);
    Session.DiagramShown := True;
    WmAddSurface(Wm, 6, 6, @Session.DiagramGrid, #$E4#$A6#$C1#$C7#$D2#$C1#$CD#$C1' '#$F7#$A6#$D2#$D4#$C1'', AppEditor);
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
  Session.Status := #$E4#$A6#$C1#$C7#$D2#$C1#$CD#$C1': ' + Rule;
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
        Session.Status := #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC''
      else
      begin
        EditInit(Session.Buffer);
        Session.Path := '';
        Session.Status := #$EE#$CF#$D7#$C9#$CA' '#$C6#$C1#$CA#$CC'';
        Session.TopLine := 0;
        Session.LeftColumn := 0;
        Session.Ready := True;
      end;
    EditorCmdOpen:
      Session.Status := #$F7#$A6#$C4#$CB#$D2#$C9#$CA#$D4#$C5' Pascal-'#$C6#$C1#$CA#$CC' '#$D5' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$A6'';
    EditorCmdDiagram:
      EditorShowDiagram(Wm, Damage);
    EditorCmdSave: EditorRequestSave;
    EditorCmdBuild, EditorCmdRun, EditorCmdBuildK, EditorCmdRunK:
      if Session.BuildBusy or Session.BuildAfterSave or Session.BuildRequested then
        Session.Status := #$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D7#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1''
      else if Session.RunBusy or Session.RunRequested then
        Session.Status := #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$D5#$D0#$C9#$CE#$A6#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5''
      else if Session.Path = '' then
        Session.Status := #$F3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$A6#$D4#$D8' '#$C6#$C1#$CA#$CC''
      else if EditModified(Session.Buffer) then
      begin
        Session.BuildKistochka := (Cmd = EditorCmdBuildK) or (Cmd = EditorCmdRunK);
        Session.RunAfterBuild := (Cmd = EditorCmdRun) or (Cmd = EditorCmdRunK);
        Session.BuildAfterSave := True;
        QueueIO(eioSave, Session.Path);
        Session.Status := #$FA#$C2#$C5#$D2#$A6#$C7#$C1#$C0' '#$D0#$C5#$D2#$C5#$C4' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1#$CD'...';
      end
      else
      begin
        Session.BuildKistochka := (Cmd = EditorCmdBuildK) or (Cmd = EditorCmdRunK);
        Session.RunAfterBuild := (Cmd = EditorCmdRun) or (Cmd = EditorCmdRunK);
        Session.BuildPath := Session.Path;
        Session.BuildRequested := True;
        if Session.BuildKistochka then
          Session.Status := #$E7#$CF#$D4#$D5#$C0' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$CF#$C0'...'
        else
          Session.Status := #$E7#$CF#$D4#$D5#$C0' '#$DA#$C1#$D0#$D5#$D3#$CB' FPC...';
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
        if not Session.BuildBusy then Session.Status := #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C1#$D0#$C9#$D4#$D5' '#$CE#$C1' '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1'...';
      end
      else Session.Status := #$FA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'';
    { EditUndo/EditRedo повертають False, коли робити н╕чого. Результат
      ран╕ше в╕дкидався, ╕ Ctrl+Z на порожн╕й ╕стор╕╖ давав повну тишу.
      Сус╕дн╕ команди в цьому ж case статус пишуть - тепер ╕ ц╕. }
    EditorCmdUndo:
      if EditUndo(Session.Buffer) then
        Session.Status := #$F3#$CB#$C1#$D3#$CF#$D7#$C1#$CE#$CF''
      else
        Session.Status := #$F3#$CB#$C1#$D3#$CF#$D7#$D5#$D7#$C1#$D4#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF'';
    EditorCmdRedo:
      if EditRedo(Session.Buffer) then
        Session.Status := #$F0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CF''
      else
        Session.Status := #$F0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$D4#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF'';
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
          Session.Status := #$F7#$C9#$C4#$A6#$CC#$A6#$D4#$D8' '#$D4#$C5#$CB#$D3#$D4' '#$A6' '#$CE#$C1#$D4#$C9#$D3#$CE#$A6#$D4#$D8' Ctrl+F'
        else if not EditFind(Session.Buffer, Session.FindText, False, False) then
          Session.Status := #$EE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF': ' + Session.FindText;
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
     (Row > EditorSourceRows) then
    Exit;
  Line := Session.TopLine + Row - 1;
  if (Line < 0) or (Line >= EditLineCount(Session.Buffer)) then
    Exit;
  TextCol := Session.LeftColumn + Col - EditorGutter;
  P := EditPosAtColumn(Session.Buffer, Line, TextCol);
  Result := True;
end;

procedure EditorMouseDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  P: TEditPos;
  I, Row, PaneTop, VisibleCount, DiagIndex: LongInt;
  D: TFpcDiagnostic;
begin
  if not EditorIsActive(Wm) then
    Exit;
  I := WindowIndex(Wm);
  Row := (Y - (Wm.Win[I].Y + TitleH)) div CellH;
  PaneTop := EditorSourceRows + 1;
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

{ Гачок для менеджера в╕кон. В╕н не може ╕мпортувати цей юн╕т (цикл),
  тому р╕шення переда╓ться покажчиком на функц╕ю. }
function EditorCloseGuard(var Wm: TWm; Idx: LongInt;
  var Damage: TRegion): Boolean;
begin
  Result := EditorCloseAllowedFor(Wm, Idx, Damage);
end;

initialization
  WmSetCloseGuard(@EditorCloseGuard);

end.
