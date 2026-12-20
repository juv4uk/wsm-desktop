{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Текстовий буфер редактора (#1472, ADR 0014): без екрана й без SysUtils, щоб пере╖хати в ядро.

  Текст це рядки байт╕в стандартного KOI8-U. Кожен байт ╓ окремою позиц╕╓ю; буфер не
  декоду╓ й не перекодову╓ вм╕ст. Кожен рядок пам'ята╓ св╕й к╕нець (LF чи CRLF), тож
  незм╕нений текст збер╕га╓ться байт у байт.

  Будь-яка зм╕на це зам╕на пром╕жку (Splice); з не╖ само╖ складаються скасування й
  повторення. Наб╕р п╕дряд скасову╓ться словами, а не по л╕тер╕.
}
unit vy_editbuf;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  UndoMax = 10000;

type
  TEditPos = record
    Line, Col: LongInt;   { з нуля; Col у байтах }
  end;

  TEditLine = record
    Text: string;
    Crlf: Boolean;        { к╕нець рядка; в останнього рядка не пишеться }
  end;

  TEditLines = array of TEditLine;

  TEditOp = record
    At: TEditPos;
    Old, New: TEditLines;             { шматки: перший ╕ останн╕й неповн╕ }
    CurBefore, AncBefore: TEditPos;
    Id: LongInt;
    Typing: Boolean;                  { наб╕р, який можна зливати з наступним }
  end;

  TEditBuf = record
    Lines: TEditLines;                { завжди щонайменше один рядок }
    Cursor, Anchor: TEditPos;         { вид╕лення м╕ж ними }
    DefaultCrlf: Boolean;             { к╕нець для нових рядк╕в }
    WantCol: LongInt;                 { бажана байтова колонка для вгору й вниз; -1 нема }
    Ops: array of TEditOp;
    OpCount, RedoCount: LongInt;      { скасован╕ лежать одразу за OpCount }
    NextId, SavedId: LongInt;
    Sealed: Boolean;                  { наступний наб╕р не зливати з попередн╕м }
  end;

procedure EditInit(out B: TEditBuf);
{ Зам╕ню╓ весь вм╕ст; ╕стор╕ю скида╓. }
procedure EditSetText(var B: TEditBuf; const Text: string);
function EditGetText(const B: TEditBuf): string;
function EditLineCount(const B: TEditBuf): LongInt;
function EditLineText(const B: TEditBuf; Line: LongInt): string;
function EditPos(Line, Col: LongInt): TEditPos;
{ Байтова колонка (один байт KOI8-U = одна позиц╕я) ╕ назад. }
function EditColumn(const B: TEditBuf; const P: TEditPos): LongInt;
function EditPosAtColumn(const B: TEditBuf; Line, Column: LongInt): TEditPos;

{ Extend = True тягне вид╕лення, ╕накше зн╕ма╓ його. Позиц╕я обмежу╓ться межами байт╕в. }
procedure EditMoveTo(var B: TEditBuf; const P: TEditPos; Extend: Boolean);
procedure EditLeft(var B: TEditBuf; Extend: Boolean);
procedure EditRight(var B: TEditBuf; Extend: Boolean);
procedure EditUp(var B: TEditBuf; Extend: Boolean; Count: LongInt);
procedure EditDown(var B: TEditBuf; Extend: Boolean; Count: LongInt);
procedure EditHome(var B: TEditBuf; Extend: Boolean);
procedure EditEnd(var B: TEditBuf; Extend: Boolean);
procedure EditWordLeft(var B: TEditBuf; Extend: Boolean);
procedure EditWordRight(var B: TEditBuf; Extend: Boolean);
procedure EditDocStart(var B: TEditBuf; Extend: Boolean);
procedure EditDocEnd(var B: TEditBuf; Extend: Boolean);
procedure EditSelectAll(var B: TEditBuf);
function EditHasSelection(const B: TEditBuf): Boolean;
{ Вид╕лений текст ╕з к╕нцями рядк╕в LF. }
function EditSelectedText(const B: TEditBuf): string;

{ Вставля╓ зам╕сть вид╕лення. Будь-як╕ к╕нц╕ рядк╕в стають к╕нцями цього файла. }
procedure EditInsert(var B: TEditBuf; const Text: string);
{ Наб╕р з клав╕атури: те саме, але к╕лька л╕тер п╕дряд скасовуються разом. }
procedure EditType(var B: TEditBuf; const Ch: string);
procedure EditBackspace(var B: TEditBuf);
procedure EditDelete(var B: TEditBuf);
function EditUndo(var B: TEditBuf): Boolean;
function EditRedo(var B: TEditBuf): Boolean;

function EditModified(const B: TEditBuf): Boolean;
procedure EditMarkSaved(var B: TEditBuf);

{ Шука╓ в межах рядка в╕д курсора (або вид╕лення), по колу; знайдене вид╕ля╓.
  Без урахування рег╕стру для латиниц╕ й кирилиц╕, якщо MatchCase = False. }
function EditFind(var B: TEditBuf; const Needle: string; MatchCase, Backward: Boolean): Boolean;

implementation

{ ---- KOI8-U: одна позиц╕я на байт ---- }

{ Межа позиц╕╖ завжди байтова; окрем╕ байти не об'╓днуються в посл╕довност╕. }
function Snap(const S: string; Col: LongInt): LongInt;
begin
  if Col < 0 then
    Exit(0);
  if Col > Length(S) then
    Exit(Length(S));
  Result := Col;
end;

function PrevCol(const S: string; Col: LongInt): LongInt;
begin
  if Col > 0 then
    Result := Col - 1
  else
    Result := 0;
end;

function NextCol(const S: string; Col: LongInt): LongInt;
begin
  if Col < Length(S) then
    Result := Col + 1
  else
    Result := Length(S);
end;

{ ---- позиц╕╖ ---- }

function EditPos(Line, Col: LongInt): TEditPos;
begin
  Result.Line := Line;
  Result.Col := Col;
end;

function Before(const A, C: TEditPos): Boolean;
begin
  Result := (A.Line < C.Line) or ((A.Line = C.Line) and (A.Col < C.Col));
end;

function Same(const A, C: TEditPos): Boolean;
begin
  Result := (A.Line = C.Line) and (A.Col = C.Col);
end;

function Clamp(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  Result := P;
  if Result.Line < 0 then
    Result := EditPos(0, 0);
  if Result.Line > High(B.Lines) then
    Result := EditPos(High(B.Lines), Length(B.Lines[High(B.Lines)].Text));
  Result.Col := Snap(B.Lines[Result.Line].Text, Result.Col);
end;

function EditColumn(const B: TEditBuf; const P: TEditPos): LongInt;
var
  Q: TEditPos;
begin
  Q := Clamp(B, P);
  Result := Q.Col;
end;

function EditPosAtColumn(const B: TEditBuf; Line, Column: LongInt): TEditPos;
begin
  Result := Clamp(B, EditPos(Line, 0));
  if (Line < 0) or (Line > High(B.Lines)) then
    Exit;
  if Column < 0 then
    Column := 0;
  if Column > Length(B.Lines[Line].Text) then
    Column := Length(B.Lines[Line].Text);
  Result.Col := Column;
end;

{ ---- розбиття тексту ---- }

{ Д╕лить за LF; CR перед LF це к╕нець CRLF. Останн╕й шматок к╕нця не ма╓. }
function Split(const Text: string): TEditLines;
var
  I, Start, N, Len: LongInt;
begin
  N := 1;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
      Inc(N);
  Result := nil;
  SetLength(Result, N);
  N := 0;
  Start := 1;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
    begin
      Len := I - Start;
      Result[N].Crlf := (Len > 0) and (Text[I - 1] = #13);
      if Result[N].Crlf then
        Dec(Len);
      Result[N].Text := Copy(Text, Start, Len);
      Inc(N);
      Start := I + 1;
    end;
  Result[N].Text := Copy(Text, Start, Length(Text) - Start + 1);
  Result[N].Crlf := False;
end;

{ Склада╓ рядки в один текст; Lf = True ставить усюди LF. Один прох╕д: великий файл. }
function Join(const L: TEditLines; Lf: Boolean): string;
var
  I, N, P: LongInt;

  procedure Put(const S: string);
  begin
    if S <> '' then
    begin
      Move(S[1], Result[P], Length(S));
      Inc(P, Length(S));
    end;
  end;

begin
  N := 0;
  for I := 0 to High(L) do
  begin
    Inc(N, Length(L[I].Text));
    if I < High(L) then
      if L[I].Crlf and not Lf then Inc(N, 2) else Inc(N, 1);
  end;
  Result := '';
  SetLength(Result, N);
  P := 1;
  for I := 0 to High(L) do
  begin
    Put(L[I].Text);
    if I < High(L) then
      if L[I].Crlf and not Lf then Put(#13#10) else Put(#10);
  end;
end;

{ ---- зам╕на пром╕жку ---- }

function Extract(const B: TEditBuf; const A, C: TEditPos): TEditLines;
var
  I, N: LongInt;
begin
  N := C.Line - A.Line + 1;
  Result := nil;
  SetLength(Result, N);
  for I := 0 to N - 1 do
    Result[I] := B.Lines[A.Line + I];
  Result[N - 1].Text := Copy(Result[N - 1].Text, 1, C.Col);
  Delete(Result[0].Text, 1, A.Col);
  Result[N - 1].Crlf := False;
end;

{ К╕нець шматка New, вставленого в позиц╕ю A. }
function EndOf(const A: TEditPos; const New: TEditLines): TEditPos;
begin
  Result.Line := A.Line + High(New);
  if High(New) = 0 then
    Result.Col := A.Col + Length(New[0].Text)
  else
    Result.Col := Length(New[High(New)].Text);
end;

procedure Splice(var B: TEditBuf; const A, C: TEditPos; const New: TEditLines);
var
  Head, Tail: string;
  TailCrlf: Boolean;
  OldN, NewN, Count, I: LongInt;
begin
  Head := Copy(B.Lines[A.Line].Text, 1, A.Col);
  Tail := Copy(B.Lines[C.Line].Text, C.Col + 1, MaxInt);
  TailCrlf := B.Lines[C.Line].Crlf;
  OldN := C.Line - A.Line + 1;
  NewN := Length(New);
  Count := Length(B.Lines);
  if NewN > OldN then
  begin
    SetLength(B.Lines, Count + NewN - OldN);
    for I := Count - 1 downto C.Line + 1 do
      B.Lines[I + NewN - OldN] := B.Lines[I];
  end
  else if NewN < OldN then
  begin
    for I := C.Line + 1 to Count - 1 do
      B.Lines[I + NewN - OldN] := B.Lines[I];
    SetLength(B.Lines, Count + NewN - OldN);
  end;
  for I := 0 to NewN - 1 do
    B.Lines[A.Line + I] := New[I];
  B.Lines[A.Line].Text := Head + B.Lines[A.Line].Text;
  B.Lines[A.Line + NewN - 1].Text := B.Lines[A.Line + NewN - 1].Text + Tail;
  B.Lines[A.Line + NewN - 1].Crlf := TailCrlf;
end;

{ Зам╕на з записом в ╕стор╕ю; курсор ста╓ за вставленим. }
procedure Change(var B: TEditBuf; const A, C: TEditPos; const New: TEditLines; Typing: Boolean);
var
  Op: TEditOp;
  I: LongInt;
  Merge: Boolean;
  Prev: string;
begin
  if Same(A, C) and (Length(New) = 1) and (New[0].Text = '') then
    Exit;
  Op.At := A;
  Op.Old := Extract(B, A, C);
  Op.New := Copy(New, 0, Length(New));
  Op.CurBefore := B.Cursor;
  Op.AncBefore := B.Anchor;
  Op.Typing := Typing and Same(A, C) and (Length(New) = 1);

  Merge := False;
  if Op.Typing and (not B.Sealed) and (B.RedoCount = 0) and (B.OpCount > 0) then
    if B.Ops[B.OpCount - 1].Typing then
    begin
      Prev := B.Ops[B.OpCount - 1].New[0].Text;
      { нове слово п╕сля пропуску це окремий крок }
      Merge := Same(EndOf(B.Ops[B.OpCount - 1].At, B.Ops[B.OpCount - 1].New), A) and
        not ((Prev <> '') and (Prev[Length(Prev)] = ' ') and (New[0].Text <> ' '));
    end;

  Splice(B, A, C, New);
  B.Cursor := EndOf(A, New);
  B.Anchor := B.Cursor;
  B.WantCol := -1;
  B.Sealed := False;
  B.RedoCount := 0;
  Inc(B.NextId);
  if Merge then
  begin
    B.Ops[B.OpCount - 1].New[0].Text := B.Ops[B.OpCount - 1].New[0].Text + New[0].Text;
    B.Ops[B.OpCount - 1].Id := B.NextId;
    Exit;
  end;
  Op.Id := B.NextId;
  if B.OpCount = UndoMax then
  begin
    for I := 1 to B.OpCount - 1 do
      B.Ops[I - 1] := B.Ops[I];
    Dec(B.OpCount);
    if B.SavedId = 0 then
      B.SavedId := -1;      { початковий стан уже не в╕дновити скасуванням }
  end;
  if B.OpCount >= Length(B.Ops) then
    SetLength(B.Ops, B.OpCount * 2 + 16);
  B.Ops[B.OpCount] := Op;
  Inc(B.OpCount);
end;

{ ---- вм╕ст ---- }

procedure EditInit(out B: TEditBuf);
begin
  B := Default(TEditBuf);
  SetLength(B.Lines, 1);
  B.WantCol := -1;
end;

procedure EditSetText(var B: TEditBuf; const Text: string);
begin
  EditInit(B);
  B.Lines := Split(Text);
  B.DefaultCrlf := (Length(B.Lines) > 1) and B.Lines[0].Crlf;
end;

function EditGetText(const B: TEditBuf): string;
begin
  Result := Join(B.Lines, False);
end;

function EditLineCount(const B: TEditBuf): LongInt;
begin
  Result := Length(B.Lines);
end;

function EditLineText(const B: TEditBuf; Line: LongInt): string;
begin
  if (Line < 0) or (Line > High(B.Lines)) then
    Exit('');
  Result := B.Lines[Line].Text;
end;

{ ---- курсор ╕ вид╕лення ---- }

procedure Place(var B: TEditBuf; const P: TEditPos; Extend: Boolean);
begin
  B.Cursor := Clamp(B, P);
  if not Extend then
    B.Anchor := B.Cursor;
  B.Sealed := True;
end;

procedure EditMoveTo(var B: TEditBuf; const P: TEditPos; Extend: Boolean);
begin
  Place(B, P, Extend);
  B.WantCol := -1;
end;

procedure SelectionBounds(const B: TEditBuf; out A, C: TEditPos);
begin
  if Before(B.Anchor, B.Cursor) then
  begin
    A := B.Anchor;
    C := B.Cursor;
  end
  else
  begin
    A := B.Cursor;
    C := B.Anchor;
  end;
end;

function EditHasSelection(const B: TEditBuf): Boolean;
begin
  Result := not Same(B.Cursor, B.Anchor);
end;

function EditSelectedText(const B: TEditBuf): string;
var
  A, C: TEditPos;
begin
  SelectionBounds(B, A, C);
  Result := Join(Extract(B, A, C), True);
end;

function LeftOf(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  if P.Col > 0 then
    Result := EditPos(P.Line, PrevCol(B.Lines[P.Line].Text, P.Col))
  else if P.Line > 0 then
    Result := EditPos(P.Line - 1, Length(B.Lines[P.Line - 1].Text))
  else
    Result := P;
end;

function RightOf(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  if P.Col < Length(B.Lines[P.Line].Text) then
    Result := EditPos(P.Line, NextCol(B.Lines[P.Line].Text, P.Col))
  else if P.Line < High(B.Lines) then
    Result := EditPos(P.Line + 1, 0)
  else
    Result := P;
end;

procedure EditLeft(var B: TEditBuf; Extend: Boolean);
var
  A, C: TEditPos;
begin
  if EditHasSelection(B) and not Extend then
  begin
    SelectionBounds(B, A, C);
    EditMoveTo(B, A, False);
  end
  else
    EditMoveTo(B, LeftOf(B, B.Cursor), Extend);
end;

procedure EditRight(var B: TEditBuf; Extend: Boolean);
var
  A, C: TEditPos;
begin
  if EditHasSelection(B) and not Extend then
  begin
    SelectionBounds(B, A, C);
    EditMoveTo(B, C, False);
  end
  else
    EditMoveTo(B, RightOf(B, B.Cursor), Extend);
end;

procedure Vertical(var B: TEditBuf; Extend: Boolean; Delta: LongInt);
var
  Line, Want: LongInt;
begin
  Want := B.WantCol;
  if Want < 0 then
    Want := EditColumn(B, B.Cursor);
  Line := B.Cursor.Line + Delta;
  if Line < 0 then Line := 0;
  if Line > High(B.Lines) then Line := High(B.Lines);
  Place(B, EditPosAtColumn(B, Line, Want), Extend);
  B.WantCol := Want;
end;

procedure EditUp(var B: TEditBuf; Extend: Boolean; Count: LongInt);
begin
  Vertical(B, Extend, -Count);
end;

procedure EditDown(var B: TEditBuf; Extend: Boolean; Count: LongInt);
begin
  Vertical(B, Extend, Count);
end;

procedure EditHome(var B: TEditBuf; Extend: Boolean);
var
  I: LongInt;
  S: string;
begin
  { спершу до першого непроб╕льного, вдруге на самий початок }
  S := B.Lines[B.Cursor.Line].Text;
  I := 0;
  while (I < Length(S)) and (S[I + 1] in [' ', #9]) do
    Inc(I);
  if B.Cursor.Col = I then
    I := 0;
  EditMoveTo(B, EditPos(B.Cursor.Line, I), Extend);
end;

procedure EditEnd(var B: TEditBuf; Extend: Boolean);
begin
  EditMoveTo(B, EditPos(B.Cursor.Line, Length(B.Lines[B.Cursor.Line].Text)), Extend);
end;

{ Л╕тера KOI8-U, цифра або п╕дкреслення; граф╕чн╕ знаки не ╓ частиною слова. }
function WordByte(C: Char): Boolean;
begin
  Result := (C in ['A'..'Z', 'a'..'z', '0'..'9', '_']) or
    (Ord(C) in [$A3, $A4, $A6, $A7, $AD, $B3, $B4, $B6, $B7, $BD]) or
    (Ord(C) >= $C0);
end;

procedure EditWordLeft(var B: TEditBuf; Extend: Boolean);
var
  P: TEditPos;
  S: string;
begin
  P := B.Cursor;
  if P.Col = 0 then
    P := LeftOf(B, P)
  else
  begin
    S := B.Lines[P.Line].Text;
    while (P.Col > 0) and not WordByte(S[P.Col]) do
      Dec(P.Col);
    while (P.Col > 0) and WordByte(S[P.Col]) do
      Dec(P.Col);
  end;
  EditMoveTo(B, P, Extend);
end;

procedure EditWordRight(var B: TEditBuf; Extend: Boolean);
var
  P: TEditPos;
  S: string;
begin
  P := B.Cursor;
  S := B.Lines[P.Line].Text;
  if P.Col = Length(S) then
    P := RightOf(B, P)
  else
  begin
    while (P.Col < Length(S)) and WordByte(S[P.Col + 1]) do
      Inc(P.Col);
    while (P.Col < Length(S)) and not WordByte(S[P.Col + 1]) do
      Inc(P.Col);
  end;
  EditMoveTo(B, P, Extend);
end;

procedure EditDocStart(var B: TEditBuf; Extend: Boolean);
begin
  EditMoveTo(B, EditPos(0, 0), Extend);
end;

procedure EditDocEnd(var B: TEditBuf; Extend: Boolean);
begin
  EditMoveTo(B, EditPos(High(B.Lines), Length(B.Lines[High(B.Lines)].Text)), Extend);
end;

procedure EditSelectAll(var B: TEditBuf);
begin
  EditDocStart(B, False);
  EditDocEnd(B, True);
end;

{ ---- зм╕ни ---- }

procedure Replace(var B: TEditBuf; const Text: string; Typing: Boolean);
var
  A, C: TEditPos;
  New: TEditLines;
  I: LongInt;
begin
  SelectionBounds(B, A, C);
  New := Split(Text);
  for I := 0 to High(New) - 1 do
    New[I].Crlf := B.DefaultCrlf;
  Change(B, A, C, New, Typing);
end;

procedure EditInsert(var B: TEditBuf; const Text: string);
begin
  Replace(B, Text, False);
end;

procedure EditType(var B: TEditBuf; const Ch: string);
begin
  if Ch <> '' then
    Replace(B, Ch, True);
end;

procedure Remove(var B: TEditBuf; const A, C: TEditPos);
var
  Empty: TEditLines;
begin
  Empty := nil;
  SetLength(Empty, 1);
  Change(B, A, C, Empty, False);
end;

procedure EditBackspace(var B: TEditBuf);
begin
  if EditHasSelection(B) then
    Replace(B, '', False)
  else
    Remove(B, LeftOf(B, B.Cursor), B.Cursor);
end;

procedure EditDelete(var B: TEditBuf);
begin
  if EditHasSelection(B) then
    Replace(B, '', False)
  else
    Remove(B, B.Cursor, RightOf(B, B.Cursor));
end;

function EditUndo(var B: TEditBuf): Boolean;
begin
  Result := B.OpCount > 0;
  if not Result then
    Exit;
  Dec(B.OpCount);
  Inc(B.RedoCount);
  Splice(B, B.Ops[B.OpCount].At, EndOf(B.Ops[B.OpCount].At, B.Ops[B.OpCount].New),
    B.Ops[B.OpCount].Old);
  B.Cursor := B.Ops[B.OpCount].CurBefore;
  B.Anchor := B.Ops[B.OpCount].AncBefore;
  B.WantCol := -1;
  B.Sealed := True;
end;

function EditRedo(var B: TEditBuf): Boolean;
begin
  Result := B.RedoCount > 0;
  if not Result then
    Exit;
  Splice(B, B.Ops[B.OpCount].At, EndOf(B.Ops[B.OpCount].At, B.Ops[B.OpCount].Old),
    B.Ops[B.OpCount].New);
  B.Cursor := EndOf(B.Ops[B.OpCount].At, B.Ops[B.OpCount].New);
  B.Anchor := B.Cursor;
  Inc(B.OpCount);
  Dec(B.RedoCount);
  B.WantCol := -1;
  B.Sealed := True;
end;

function TopId(const B: TEditBuf): LongInt;
begin
  if B.OpCount = 0 then
    Result := 0
  else
    Result := B.Ops[B.OpCount - 1].Id;
end;

function EditModified(const B: TEditBuf): Boolean;
begin
  Result := TopId(B) <> B.SavedId;
end;

procedure EditMarkSaved(var B: TEditBuf);
begin
  B.SavedId := TopId(B);
  B.Sealed := True;
end;

{ ---- пошук ---- }

{ Зводить велик╕ л╕тери KOI8-U до малих без зм╕ни довжини рядка. }
function Fold(const S: string): string;
var
  I, B: LongInt;
begin
  Result := S;
  UniqueString(Result);
  for I := 1 to Length(Result) do
  begin
    B := Ord(Result[I]);
    if (B >= Ord('A')) and (B <= Ord('Z')) then
      Result[I] := Chr(B + 32)
    else if (B >= $E0) and (B <= $FF) then
      Result[I] := Chr(B - $20)
    else
      case B of
        $B3: Result[I] := Chr($A3);
        $B4: Result[I] := Chr($A4);
        $B6: Result[I] := Chr($A6);
        $B7: Result[I] := Chr($A7);
        $BD: Result[I] := Chr($AD);
      end;
  end;
end;

function EditFind(var B: TEditBuf; const Needle: string; MatchCase, Backward: Boolean): Boolean;
var
  A, C, From: TEditPos;
  N, Hay: string;
  Step, Line, Col, Found, P: LongInt;
begin
  Result := False;
  if (Needle = '') or (Pos(#10, Needle) > 0) then
    Exit;
  if MatchCase then N := Needle else N := Fold(Needle);
  SelectionBounds(B, A, C);
  if Backward then From := A else From := C;
  { на останньому кроц╕ знову рядок, з якого почали: його друга частина }
  for Step := 0 to Length(B.Lines) do
  begin
    if Backward then
      Line := (From.Line - Step + 2 * Length(B.Lines)) mod Length(B.Lines)
    else
      Line := (From.Line + Step) mod Length(B.Lines);
    if MatchCase then
      Hay := B.Lines[Line].Text
    else
      Hay := Fold(B.Lines[Line].Text);
    Found := -1;
    if Backward then
    begin
      { останн╓ входження, що к╕нча╓ться не п╕зн╕ше меж╕ }
      if Step = 0 then Col := From.Col else Col := Length(Hay);
      P := Pos(N, Hay);
      while (P > 0) and (P - 1 + Length(N) <= Col) do
      begin
        Found := P - 1;
        P := Pos(N, Hay, P + 1);
      end;
    end
    else
    begin
      if Step = 0 then Col := From.Col else Col := 0;
      P := Pos(N, Hay, Col + 1);
      if P > 0 then
        Found := P - 1;
    end;
    if Found >= 0 then
    begin
      EditMoveTo(B, EditPos(Line, Found), False);
      EditMoveTo(B, EditPos(Line, Found + Length(N)), True);
      Exit(True);
    end;
  end;
end;

end.
