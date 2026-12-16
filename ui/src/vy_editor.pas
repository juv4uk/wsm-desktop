{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вбудований графічний редактор Pascal для єдиного UI «Вишня» (#1473).

  Буфер і правила редагування належать vy_editbuf. Цей модуль лише показує його
  в системному вікні, перетворює події на дії буфера й малює монохромну підсвітку.
  Файлових або процесних залежностей тут немає: читання/запис лишаються в host.
}
unit vy_editor;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_cells, vy_ctrl, vy_events, vy_layout, vy_editbuf;

const
  EditorApp = 8;
  EditorCmdNew = CmdAppBase + 40;
  EditorCmdSave = CmdAppBase + 41;
  EditorCmdSaveAs = CmdAppBase + 42;
  EditorCmdUndo = CmdAppBase + 43;
  EditorCmdRedo = CmdAppBase + 44;
  EditorCmdSelectAll = CmdAppBase + 45;

{ Відкриває або піднімає системне вікно редактора й просить host прочитати файл. }
procedure EditorOpenPath(var Wm: TWm; const Path: string; var Damage: TRegion);
procedure EditorNew(var Wm: TWm; var Damage: TRegion);
function EditorFocused(const Wm: TWm): Boolean;
function EditorIsPascalKeyword(const Token: string): Boolean;
function EditorModified: Boolean;
function EditorBlocksCloseClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
function EditorBlockClose(var Wm: TWm; var Damage: TRegion): Boolean;
function EditorCurrentPath: string;
function EditorText: string;

{ Обробка клавіш і миші виконується CoreHandle в межах спільного менеджера вікон. }
function EditorHandleKey(var Wm: TWm; const E: TEvent; var Damage: TRegion): Boolean;
function EditorHandleMouse(var Wm: TWm; const E: TEvent; var Damage: TRegion): Boolean;
procedure EditorTake(var Wm: TWm; var Damage: TRegion);
procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
procedure EditorSaveAsDialog(var Wm: TWm; var Damage: TRegion);
procedure EditorNotice(const Message: string);

{ Одноразові запити host-шару. Повернення True забирає запит із черги. }
function EditorTakeLoadRequest(out Path: string): Boolean;
procedure EditorAcceptLoad(var Wm: TWm; const Path, ErrorText: string; var Buffer: TEditBuf; var Damage: TRegion);
function EditorTakeSaveRequest(out Path: string; out Buffer: TEditBuf): Boolean;
procedure EditorFinishSave(var Wm: TWm; const Path, ErrorText: string; var Buffer: TEditBuf; var Damage: TRegion);
procedure EditorRequestSave(const Path: string);

implementation

uses
  vy_text;

const
  EditorCols = 80;
  EditorRows = 25;
  EditorTextRows = EditorRows - 1;
  EditorGutter = 4;
  EditorCodeCols = EditorCols - EditorGutter;
  EditorTitle = 'Редактор Pascal';

var
  GActive: Boolean = False;
  GWindowId: LongInt = 0;
  GSaveDialogId: LongInt = 0;
  GSaveDialog: TDialog;
  GBuffer: TEditBuf;
  GGrid: TCellGrid;
  GPath: string[255];
  GStatus: string[127];
  GTopLine, GLeftColumn: LongInt;
  GMouseSelecting: Boolean = False;
  GLoadPending, GSavePending: Boolean;
  GLoadPath, GSavePath: string;

function MinI(A, B: LongInt): LongInt;
begin
  if A < B then Result := A else Result := B;
end;

function MaxI(A, B: LongInt): LongInt;
begin
  if A > B then Result := A else Result := B;
end;

function ActiveIndex(const Wm: TWm): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if GWindowId = 0 then Exit;
  for I := Wm.Count - 1 downto 0 do
    if Wm.Win[I].Id = GWindowId then
      Exit(I);
end;

function EditorFocused(const Wm: TWm): Boolean;
var
  I: LongInt;
begin
  I := ActiveIndex(Wm);
  Result := GActive and (I >= 0) and (I = ActiveTop(Wm)) and
    not Wm.Win[I].Minimized and (Wm.MenuSel < 0) and (GSaveDialogId = 0);
end;

function EditorModified: Boolean;
begin
  Result := GActive and EditModified(GBuffer);
end;

function EditorCurrentPath: string;
begin
  Result := GPath;
end;

function EditorText: string;
begin
  if GActive then Result := EditGetText(GBuffer) else Result := '';
end;

function NumberText(N: LongInt): string;
begin
  Str(N, Result);
end;

procedure EditorRender(var Wm: TWm; var Damage: TRegion); forward;

function EditorBlocksCloseClick(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if not EditorModified then Exit;
  I := ActiveIndex(Wm);
  if (I < 0) or (I <> ActiveTop(Wm)) then Exit;
  if (Y >= Wm.Win[I].Y) and (Y < Wm.Win[I].Y + TitleH) and
     (X >= Wm.Win[I].X + Wm.Win[I].W - 10) and (X <= Wm.Win[I].X + Wm.Win[I].W) then
  begin
    EditorNotice('Спершу збережіть зміни');
    EditorRender(Wm, Damage);
    Result := True;
  end;
end;

procedure EditorNotice(const Message: string);
begin
  GStatus := Message;
end;

function EditorBlockClose(var Wm: TWm; var Damage: TRegion): Boolean;
begin
  Result := EditorFocused(Wm) and EditorModified;
  if Result then
  begin
    EditorNotice('Спершу збережіть зміни');
    EditorRender(Wm, Damage);
  end;
end;

procedure EditorMenu(var Wm: TWm; var Damage: TRegion);
begin
  WmAppSetName(Wm, EditorApp, 'Редактор Pascal');
  WmAppSetMenuName(Wm, EditorApp, 0, 'Файл');
  WmAppSetMenuName(Wm, EditorApp, 1, 'Правка');
  WmAppAddItem(Wm, EditorApp, 0, 'Новий', 'Ctrl+N', EditorCmdNew);
  WmAppAddItem(Wm, EditorApp, 0, 'Зберегти', 'Ctrl+S', EditorCmdSave);
  WmAppAddItem(Wm, EditorApp, 0, 'Зберегти як...', 'Ctrl+Shift+S', EditorCmdSaveAs);
  WmAppAddItem(Wm, EditorApp, 1, 'Скасувати', 'Ctrl+Z', EditorCmdUndo);
  WmAppAddItem(Wm, EditorApp, 1, 'Повторити', 'Ctrl+Y', EditorCmdRedo);
  WmAppAddItem(Wm, EditorApp, 1, 'Виділити все', 'Ctrl+A', EditorCmdSelectAll);
  WmMenuReload(Wm);
  WmMenuSync(Wm, Damage);
end;

procedure EditorDamage(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := ActiveIndex(Wm);
  if I >= 0 then
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure EditorEnsureVisible;
var
  Row, Col: LongInt;
begin
  Row := GBuffer.Cursor.Line;
  Col := EditColumn(GBuffer, GBuffer.Cursor);
  if Row < GTopLine then
    GTopLine := Row
  else if Row >= GTopLine + EditorTextRows then
    GTopLine := Row - EditorTextRows + 1;
  if Col < GLeftColumn then
    GLeftColumn := Col
  else if Col >= GLeftColumn + EditorCodeCols then
    GLeftColumn := Col - EditorCodeCols + 1;
  if GTopLine < 0 then GTopLine := 0;
  if GLeftColumn < 0 then GLeftColumn := 0;
end;

function IsIdentifierStart(C: Byte): Boolean;
begin
  Result := (C >= Ord('A')) and (C <= Ord('Z')) or
    (C >= Ord('a')) and (C <= Ord('z')) or (C = Ord('_')) or (C >= $80);
end;

function IsIdentifierByte(C: Byte): Boolean;
begin
  Result := IsIdentifierStart(C) or ((C >= Ord('0')) and (C <= Ord('9')));
end;

function LowerAscii(const S: string): string;
var
  I: LongInt;
  C: Byte;
begin
  Result := S;
  for I := 1 to Length(Result) do
  begin
    C := Ord(Result[I]);
    if (C >= Ord('A')) and (C <= Ord('Z')) then
      Result[I] := Chr(C + 32);
  end;
end;

function PascalKeyword(const S: string): Boolean;
begin
  Result := False;
  { Довжина тут — довжина ASCII-слова в байтах після LowerAscii.
    Не переносити ключове слово до іншої групи: інакше токен тихо не підсвітиться. }
  case Length(S) of
    2: Result := (S = 'if') or (S = 'in') or (S = 'is') or (S = 'or') or
                 (S = 'do') or (S = 'of') or (S = 'to') or (S = 'as');
    3: Result := (S = 'and') or (S = 'end') or (S = 'for') or (S = 'div') or
                 (S = 'mod') or (S = 'not') or (S = 'set') or (S = 'try') or
                 (S = 'var') or (S = 'shl') or (S = 'shr') or (S = 'out') or
                 (S = 'nil') or (S = 'asm') or (S = 'xor');
    4: Result := (S = 'else') or (S = 'then') or (S = 'uses') or (S = 'type') or
                 (S = 'unit') or (S = 'case') or (S = 'true') or (S = 'with') or
                 (S = 'read') or (S = 'exit') or (S = 'goto') or (S = 'file') or
                 (S = 'text');
    5: Result := (S = 'begin') or (S = 'const') or (S = 'until') or (S = 'while') or
                 (S = 'array') or (S = 'class') or (S = 'raise') or (S = 'false') or
                 (S = 'label') or (S = 'break') or (S = 'write') or (S = 'final') or (S = 'cdecl');
    6: Result := (S = 'record') or (S = 'repeat') or (S = 'packed') or
                 (S = 'object') or (S = 'string') or (S = 'public') or
                 (S = 'static') or (S = 'except') or (S = 'inline') or
                 (S = 'readln') or (S = 'pascal') or (S = 'export') or
                 (S = 'downto') or (S = 'strict');
    7: Result := (S = 'program') or (S = 'library') or (S = 'default') or
                 (S = 'virtual') or (S = 'finally') or (S = 'dispose') or
                 (S = 'generic') or (S = 'writeln') or (S = 'pointer') or
                 (S = 'forward') or (S = 'stdcall') or (S = 'dynamic') or
                 (S = 'exports') or (S = 'package') or (S = 'varargs') or
                 (S = 'private') or (S = 'message');
    8: Result := (S = 'function') or (S = 'operator') or (S = 'external') or
                 (S = 'absolute') or (S = 'overload') or (S = 'override') or
                 (S = 'platform') or (S = 'continue') or (S = 'safecall') or
                 (S = 'register') or (S = 'abstract') or (S = 'property') or
                 (S = 'contains') or
                 (S = 'requires') or (S = 'resource');
    9: Result := (S = 'procedure') or (S = 'interface') or (S = 'threadvar') or
                 (S = 'published') or (S = 'assembler') or (S = 'inherited');
    10: Result := (S = 'destructor') or (S = 'deprecated') or
                  (S = 'implements') or (S = 'specialize');
    11: Result := (S = 'constructor') or (S = 'reintroduce');
    12: Result := (S = 'finalization');
    13: Result := (S = 'dispinterface');
    14: Result := (S = 'implementation') or (S = 'initialization') or
                  (S = 'resourcestring');
  end;
end;

{ Окрема тестована класифікація потрібна, щоб помилки довжин не губилися в малюнку. }
function EditorIsPascalKeyword(const Token: string): Boolean;
begin
  Result := PascalKeyword(LowerAscii(Token));
end;

procedure Mark(var Attr: array of LongInt; First, Last: LongInt; Style: LongInt);
var
  I: LongInt;
begin
  for I := First to Last do
    if (I >= 1) and (I <= High(Attr)) then
      Attr[I] := Attr[I] or Style;
end;

procedure ScanPascal(const S: string; var InParenComment, InBraceComment: Boolean;
  out Attr: array of LongInt);
var
  I, J, N: LongInt;
  Ch: Char;
  Token: string;
begin
  for I := 0 to High(Attr) do Attr[I] := 0;
  I := 1;
  while I <= Length(S) do
  begin
    if InParenComment then
    begin
      J := I;
      while (J < Length(S)) and not ((S[J] = '*') and (S[J + 1] = ')')) do Inc(J);
      if (J < Length(S)) then
      begin
        Mark(Attr, I, J + 1, AttrDim);
        I := J + 2;
        InParenComment := False;
      end
      else
      begin
        Mark(Attr, I, Length(S), AttrDim);
        Exit;
      end;
    end
    else if InBraceComment then
    begin
      J := I;
      while (J <= Length(S)) and (S[J] <> '}') do Inc(J);
      Mark(Attr, I, MinI(J, Length(S)), AttrDim);
      if J <= Length(S) then
      begin
        I := J + 1;
        InBraceComment := False;
      end
      else
        Exit;
    end
    else if (I < Length(S)) and (S[I] = '/') and (S[I + 1] = '/') then
    begin
      Mark(Attr, I, Length(S), AttrDim);
      Exit;
    end
    else if (I < Length(S)) and (S[I] = '(') and (S[I + 1] = '*') then
    begin
      InParenComment := True;
      Continue;
    end
    else if S[I] = '{' then
    begin
      InBraceComment := True;
      Continue;
    end
    else if S[I] = '''' then
    begin
      J := I + 1;
      while J <= Length(S) do
      begin
        if S[J] = '''' then
        begin
          if (J < Length(S)) and (S[J + 1] = '''') then
            Inc(J, 2)
          else
            Break;
        end
        else
          Inc(J);
      end;
      Mark(Attr, I, MinI(J, Length(S)), AttrInverse);
      I := J + 1;
    end
    else if IsIdentifierStart(Ord(S[I])) then
    begin
      J := I + 1;
      while (J <= Length(S)) and IsIdentifierByte(Ord(S[J])) do Inc(J);
      Token := LowerAscii(Copy(S, I, J - I));
      if PascalKeyword(Token) then
        Mark(Attr, I, J - 1, AttrUnderline);
      I := J;
    end
    else
    begin
      Ch := S[I];
      if (Ch >= '0') and (Ch <= '9') then
      begin
        J := I + 1;
        while (J <= Length(S)) and (S[J] in ['0'..'9', 'A'..'F', 'a'..'f', 'x', 'X']) do Inc(J);
        Mark(Attr, I, J - 1, AttrBold);
        I := J;
      end
      else
        Inc(I);
    end;
  end;
end;

function SelectedAt(Line, ByteCol: LongInt): Boolean;
var
  A, C: TEditPos;
begin
  if not EditHasSelection(GBuffer) then Exit(False);
  if (GBuffer.Anchor.Line < GBuffer.Cursor.Line) or
     ((GBuffer.Anchor.Line = GBuffer.Cursor.Line) and (GBuffer.Anchor.Col < GBuffer.Cursor.Col)) then
  begin
    A := GBuffer.Anchor;
    C := GBuffer.Cursor;
  end
  else
  begin
    A := GBuffer.Cursor;
    C := GBuffer.Anchor;
  end;
  Result := ((Line > A.Line) or ((Line = A.Line) and (ByteCol >= A.Col))) and
            ((Line < C.Line) or ((Line = C.Line) and (ByteCol < C.Col)));
end;

procedure RenderLine(LineNo, Row: LongInt; var InParenComment, InBraceComment: Boolean);
var
  S, Num: string;
  Attr: array of LongInt;
  I, Cp, CellCol, ByteCol, StartByte, G: LongInt;
begin
  if (LineNo < 0) or (LineNo >= EditLineCount(GBuffer)) then Exit;
  S := EditLineText(GBuffer, LineNo);
  SetLength(Attr, Length(S) + 1);
  ScanPascal(S, InParenComment, InBraceComment, Attr);
  Num := NumberText(LineNo + 1);
  while Length(Num) < EditorGutter do Num := ' ' + Num;
  for G := 1 to EditorGutter do
    GridPut(GGrid, G - 1, Row, Ord(Num[G]), AttrDim);
  CellCol := 0;
  ByteCol := 1;
  while ByteCol <= Length(S) do
  begin
    StartByte := ByteCol;
    Cp := NextCodePoint(S, ByteCol);
    if CellCol >= GLeftColumn then
    begin
      I := EditorGutter + CellCol - GLeftColumn;
      if (I >= EditorGutter) and (I < EditorCols) then
      begin
        if SelectedAt(LineNo, StartByte - 1) then
          Attr[StartByte] := Attr[StartByte] or AttrInverse;
        GridPut(GGrid, I, Row, Cp, Attr[StartByte]);
      end;
    end;
    Inc(CellCol);
  end;
end;

procedure EditorRender(var Wm: TWm; var Damage: TRegion);
var
  R, L, I, Col, BytePos, Cp: LongInt;
  InParen, InBrace: Boolean;
  S, Status: string;
begin
  if not GActive then Exit;
  EditorEnsureVisible;
  GridClear(GGrid);
  InParen := False;
  InBrace := False;
  for L := 0 to GTopLine - 1 do
  begin
    S := EditLineText(GBuffer, L);
    I := 1;
    while I <= Length(S) do
    begin
      if InParen then
      begin
        while (I < Length(S)) and not ((S[I] = '*') and (S[I + 1] = ')')) do Inc(I);
        if (I < Length(S)) then begin Inc(I, 2); InParen := False; end else I := Length(S) + 1;
      end
      else if InBrace then
      begin
        while (I <= Length(S)) and (S[I] <> '}') do Inc(I);
        if I <= Length(S) then begin Inc(I); InBrace := False; end;
      end
      else if (I < Length(S)) and (S[I] = '(') and (S[I + 1] = '*') then begin InParen := True; Inc(I, 2); end
      else if S[I] = '{' then begin InBrace := True; Inc(I); end
      else Inc(I);
    end;
  end;
  for R := 0 to EditorTextRows - 1 do
  begin
    L := GTopLine + R;
    RenderLine(L, R, InParen, InBrace);
  end;
  { курсор: обернена порожня клітинка, на якій продовжується набір }
  if (GBuffer.Cursor.Line >= GTopLine) and (GBuffer.Cursor.Line < GTopLine + EditorTextRows) then
  begin
    Col := EditColumn(GBuffer, GBuffer.Cursor);
    Col := Col - GLeftColumn + EditorGutter;
    if (Col >= EditorGutter) and (Col < EditorCols) then
    begin
      S := EditLineText(GBuffer, GBuffer.Cursor.Line);
      BytePos := GBuffer.Cursor.Col + 1;
      if BytePos <= Length(S) then Cp := NextCodePoint(S, BytePos) else Cp := Ord(' ');
      R := GBuffer.Cursor.Line - GTopLine;
      GridPut(GGrid, Col, R, Cp, AttrInverse);
    end;
  end;
  { Рядок стану займає останню клітинку сітки. }
  if GPath <> '' then S := GPath else S := 'Новий файл';
  if EditModified(GBuffer) then Status := '* ' + S else Status := '  ' + S;
  Status := Status + '  ' + NumberText(GBuffer.Cursor.Line + 1) + ':' +
    NumberText(EditColumn(GBuffer, GBuffer.Cursor) + 1);
  if GStatus <> '' then Status := GStatus + ' | ' + Status;
  GridText(GGrid, 0, EditorRows - 1, FitText(Status, GridPixelW(GGrid)), AttrInverse);
  EditorDamage(Wm, Damage);
end;

procedure EditorEnsureMenu(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.Apps[EditorApp].Name = '' then
    EditorMenu(Wm, Damage);
end;

procedure EditorCreateWindow(var Wm: TWm; var Damage: TRegion);
begin
  if ActiveIndex(Wm) >= 0 then
  begin
    WmRaiseApp(Wm, EditorApp, Damage);
    Exit;
  end;
  GridInit(GGrid, EditorCols, EditorRows);
  EditInit(GBuffer);
  if WmAddSurface(Wm, 20, 18, @GGrid, EditorTitle, EditorApp) then
  begin
    GWindowId := Wm.Win[Wm.Count - 1].Id;
    GActive := True;
    GTopLine := 0;
    GLeftColumn := 0;
    EditorEnsureMenu(Wm, Damage);
    EditorDamage(Wm, Damage);
  end
  else
    EditorNotice('Немає місця для вікна');
end;

procedure EditorOpenPath(var Wm: TWm; const Path: string; var Damage: TRegion);
begin
  if EditorModified then
  begin
    EditorNotice('Спершу збережіть зміни');
    EditorRender(Wm, Damage);
    Exit;
  end;
  EditorCreateWindow(Wm, Damage);
  if not GActive then Exit;
  GLoadPath := Path;
  GLoadPending := True;
  GStatus := 'Відкриваю файл...';
  EditorRender(Wm, Damage);
end;

procedure EditorNew(var Wm: TWm; var Damage: TRegion);
begin
  if EditorModified then
  begin
    EditorNotice('Спершу збережіть зміни');
    EditorRender(Wm, Damage);
    Exit;
  end;
  EditorCreateWindow(Wm, Damage);
  EditInit(GBuffer);
  GPath := '';
  GStatus := 'Новий файл';
  GTopLine := 0;
  GLeftColumn := 0;
  EditorRender(Wm, Damage);
end;

function EditorHandleKey(var Wm: TWm; const E: TEvent; var Damage: TRegion): Boolean;
var
  K, Col: LongInt;
  Extend: Boolean;
  S: string;
begin
  Result := False;
  if not EditorFocused(Wm) or (E.Kind <> evKey) then Exit;
  K := WmAppKeyCommand(Wm, EditorApp, E.Key, E.Mods);
  if K >= 0 then
  begin
    { WmAppKeyCommand повертає Cmd без CmdAppBase; черга ж приймає повний ID. }
    WmPostAppCmd(Wm, EditorApp, CmdAppBase + K);
    Exit(True);
  end;
  if K = -2 then Exit(True);
  Extend := (E.Mods and modShift) <> 0;
  if (E.Mods and (modCtrl or modAlt or modSuper)) <> 0 then
    Exit(True);
  case E.Key of
    kLeft: EditLeft(GBuffer, Extend);
    kRight: EditRight(GBuffer, Extend);
    kUp: EditUp(GBuffer, Extend, 1);
    kDown: EditDown(GBuffer, Extend, 1);
    kHome: EditHome(GBuffer, Extend);
    kEnd: EditEnd(GBuffer, Extend);
    kPgUp: EditUp(GBuffer, Extend, EditorTextRows);
    kPgDn: EditDown(GBuffer, Extend, EditorTextRows);
    kBackspace: EditBackspace(GBuffer);
    kDel: EditDelete(GBuffer);
    kEnter: EditType(GBuffer, #10);
    kTab: EditType(GBuffer, '  ');
    kEsc: begin
      if EditHasSelection(GBuffer) then
        EditMoveTo(GBuffer, GBuffer.Cursor, False);
    end;
  else
    S := KeyText(LayoutCur, E.Key, E.Mods);
    if S <> '' then EditType(GBuffer, S) else Exit(True);
  end;
  GStatus := '';
  EditorRender(Wm, Damage);
  Result := True;
end;

function EditorHandleMouse(var Wm: TWm; const E: TEvent; var Damage: TRegion): Boolean;
var
  I, Col, Row, DocCol: LongInt;
  P: TEditPos;
begin
  Result := False;
  if not GActive then Exit;
  if GSaveDialogId <> 0 then
  begin
    if E.Kind = evMouseUp then GMouseSelecting := False;
    Exit;
  end;
  I := ActiveIndex(Wm);
  if (I < 0) or (I <> ActiveTop(Wm)) or Wm.Win[I].Minimized then Exit;
  if (E.X < Wm.Win[I].X + 1) or (E.X >= Wm.Win[I].X + 1 + GridPixelW(GGrid)) or
     (E.Y < Wm.Win[I].Y + TitleH) or (E.Y >= Wm.Win[I].Y + TitleH + GridPixelH(GGrid)) then
  begin
    if E.Kind = evMouseUp then GMouseSelecting := False;
    Exit;
  end;
  Col := (E.X - (Wm.Win[I].X + 1)) div CellW;
  Row := (E.Y - (Wm.Win[I].Y + TitleH)) div CellH;
  if Row >= EditorTextRows then
  begin
    if E.Kind = evMouseUp then GMouseSelecting := False;
    Exit;
  end;
  if Col < EditorGutter then DocCol := 0
  else DocCol := GLeftColumn + Col - EditorGutter;
  P := EditPosAtColumn(GBuffer, GTopLine + Row, DocCol);
  case E.Kind of
    evMouseDown, evMouseDouble:
      begin
        EditMoveTo(GBuffer, P, False);
        GMouseSelecting := True;
      end;
    evMouseMove:
      if GMouseSelecting then
        EditMoveTo(GBuffer, P, True);
    evMouseUp:
      GMouseSelecting := False;
  else
    Exit;
  end;
  EditorRender(Wm, Damage);
  Result := True;
end;

procedure EditorCommand(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
begin
  if not GActive then Exit;
  case Cmd of
    EditorCmdNew: EditorNew(Wm, Damage);
    EditorCmdUndo:
      if EditUndo(GBuffer) then begin GStatus := ''; EditorRender(Wm, Damage); end;
    EditorCmdRedo:
      if EditRedo(GBuffer) then begin GStatus := ''; EditorRender(Wm, Damage); end;
    EditorCmdSelectAll:
      begin EditSelectAll(GBuffer); EditorRender(Wm, Damage); end;
  end;
end;

procedure EditorSaveAsDialog(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  if not GActive then Exit;
  if GSaveDialogId <> 0 then Exit;
  DlgInit(GSaveDialog);
  GSaveDialog.CancelCmd := 2;
  DlgLabel(GSaveDialog, 8, 6, 'Повний шлях до файла:');
  DlgField(GSaveDialog, 8, 20, 176, GPath);
  DlgButton(GSaveDialog, 18, 42, 72, 'Зберегти', 1, True);
  DlgButton(GSaveDialog, 100, 42, 72, 'Скасувати', 2, False);
  GSaveDialog.Focus := 1;
  if WmAddDialog(Wm, (Wm.ScreenW - 198) div 2, (Wm.ScreenH - 86) div 2,
    198, 62, @GSaveDialog, 'Зберегти як', EditorApp) then
  begin
    I := Wm.Count - 1;
    GSaveDialogId := Wm.Win[I].Id;
    EditorDamage(Wm, Damage);
    RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    WmMenuSync(Wm, Damage);
  end
  else
    EditorNotice('Не вдалося відкрити діалог');
end;

procedure EditorTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
  P: string;
begin
  if not GActive then Exit;
  if ActiveIndex(Wm) < 0 then
  begin
    GActive := False;
    GWindowId := 0;
    GMouseSelecting := False;
    Exit;
  end;
  if GSaveDialogId = 0 then Exit;
  I := -1;
  for R := 0 to Wm.Count - 1 do
    if Wm.Win[R].Id = GSaveDialogId then I := R;
  if I < 0 then
  begin
    GSaveDialogId := 0;
    Exit;
  end;
  R := DlgTakeResult(GSaveDialog);
  if R = 1 then
  begin
    P := DlgFieldText(GSaveDialog, 1);
    WmCloseTop(Wm, Damage);
    GSaveDialogId := 0;
    if P <> '' then EditorRequestSave(P) else EditorNotice('Шлях порожній');
  end
  else if R = 2 then
  begin
    WmCloseTop(Wm, Damage);
    GSaveDialogId := 0;
  end;
end;

function EditorTakeLoadRequest(out Path: string): Boolean;
begin
  Result := GLoadPending;
  Path := GLoadPath;
  if Result then
  begin
    GLoadPending := False;
    GLoadPath := '';
  end;
end;

procedure EditorAcceptLoad(var Wm: TWm; const Path, ErrorText: string; var Buffer: TEditBuf; var Damage: TRegion);
begin
  if not GActive then Exit;
  if ErrorText = '' then
  begin
    GBuffer := Buffer;
    GPath := Path;
    EditMarkSaved(GBuffer);
    GTopLine := 0;
    GLeftColumn := 0;
    GStatus := '';
  end
  else
  begin
    { Збій відкриття не повинен від'єднувати попередній чистий документ від шляху. }
    GStatus := ErrorText;
  end;
  EditorRender(Wm, Damage);
end;

function EditorTakeSaveRequest(out Path: string; out Buffer: TEditBuf): Boolean;
begin
  Result := GSavePending;
  Path := GSavePath;
  if Result then
  begin
    GSavePending := False;
    GSavePath := '';
    Buffer := GBuffer;
  end;
end;

procedure EditorFinishSave(var Wm: TWm; const Path, ErrorText: string; var Buffer: TEditBuf; var Damage: TRegion);
begin
  if not GActive then Exit;
  if ErrorText = '' then
  begin
    GBuffer := Buffer;
    GPath := Path;
    GStatus := 'Збережено';
  end
  else
    GStatus := ErrorText;
  EditorRender(Wm, Damage);
end;

procedure EditorRequestSave(const Path: string);
begin
  if (Path = '') or not GActive then Exit;
  GSavePath := Path;
  GSavePending := True;
  GStatus := 'Зберігаю...';
end;

end.
