{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Текстовий буфер редактора (#1472, ADR 0014): без екрана й без SysUtils, щоб переїхати в ядро.

  Текст зберігається без перекодування; UTF-8 курсор стоїть лише між кодовими точками.
  Позиції й колонки залишаються байтовими зсувами, а не кількістю символів. Кожен рядок
  пам'ятає свій кінець (LF чи CRLF), тож незмінений текст зберігається байт у байт.

  Будь-яка зміна це заміна проміжку (Splice); з неї самої складаються скасування й
  повторення. Набір підряд скасовується словами, а не по літері.
}
unit vy_editbuf;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  UndoMax = 10000;

type
  TEditPos = record
    Line, Col: LongInt;   { з нуля; Col у байтах UTF-8, на межі кодової точки }
  end;

  TEditLine = record
    Text: string;
    Crlf: Boolean;        { кінець рядка; в останнього рядка не пишеться }
  end;

  TEditLines = array of TEditLine;

  TEditOp = record
    At: TEditPos;
    Old, New: TEditLines;             { шматки: перший і останній неповні }
    CurBefore, AncBefore: TEditPos;
    Id: LongInt;
    Typing: Boolean;                  { набір, який можна зливати з наступним }
  end;

  TEditBuf = record
    Lines: TEditLines;                { завжди щонайменше один рядок }
    Cursor, Anchor: TEditPos;         { виділення між ними }
    DefaultCrlf: Boolean;             { кінець для нових рядків }
    WantCol: LongInt;                 { бажаний байтовий зсув для вгору й вниз; -1 нема }
    Ops: array of TEditOp;
    OpCount, RedoCount: LongInt;      { скасовані лежать одразу за OpCount }
    NextId, SavedId: LongInt;
    Sealed: Boolean;                  { наступний набір не зливати з попереднім }
  end;

procedure EditInit(var B: TEditBuf);
{ Замінює весь вміст; історію скидає. }
procedure EditSetText(var B: TEditBuf; const Text: string);
function EditGetText(const B: TEditBuf): string;
function EditLineCount(const B: TEditBuf): LongInt;
function EditLineText(const B: TEditBuf; Line: LongInt): string;
function EditPos(Line, Col: LongInt): TEditPos;
{ Байтовий зсув UTF-8 на межі кодової точки і назад. }
function EditColumn(const B: TEditBuf; const P: TEditPos): LongInt;
function EditPosAtColumn(const B: TEditBuf; Line, Column: LongInt): TEditPos;

{ Extend = True тягне виділення, інакше знімає його. Позиція зсувається на межу UTF-8. }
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
{ Виділений текст із кінцями рядків LF. }
function EditSelectedText(const B: TEditBuf): string;

{ Вставляє замість виділення. Будь-які кінці рядків стають кінцями цього файла. }
procedure EditInsert(var B: TEditBuf; const Text: string);
{ Набір з клавіатури: те саме, але кілька літер підряд скасовуються разом. }
procedure EditType(var B: TEditBuf; const Ch: string);
procedure EditBackspace(var B: TEditBuf);
procedure EditDelete(var B: TEditBuf);
function EditUndo(var B: TEditBuf): Boolean;
function EditRedo(var B: TEditBuf): Boolean;

function EditModified(const B: TEditBuf): Boolean;
procedure EditMarkSaved(var B: TEditBuf);

{ Шукає в межах рядка від курсора (або виділення), по колу; знайдене виділяє.
  Без урахування регістру для латиниці й кирилиці, якщо MatchCase = False. }
function EditFind(var B: TEditBuf; const Needle: string; MatchCase, Backward: Boolean): Boolean;

implementation

uses
  vy_utf8;

{ ---- UTF-8 межі кодових точок ---- }

function Snap(const S: string; Col: LongInt): LongInt;
var
  Start, P: LongInt;
begin
  if Col < 0 then
    Exit(0);
  if Col > Length(S) then
    Exit(Length(S));
  Snap := Col;
  if (Col <= 0) or (Col >= Length(S)) or
     ((Ord(S[Col + 1]) and $C0) <> $80) then
    Exit;
  Start := Col;
  while (Start > 0) and ((Ord(S[Start + 1]) and $C0) = $80) do
    Dec(Start);
  P := Start + 1;
  NextUtf8CodePoint(RawByteString(S), P);
  if P - 1 > Col then
    Snap := Start;
end;

function PrevCol(const S: string; Col: LongInt): LongInt;
var
  Start, P: LongInt;
begin
  if Col <= 0 then
    Exit(0);
  Start := Col;
  while (Start > 1) and ((Ord(S[Start]) and $C0) = $80) do
    Dec(Start);
  P := Start;
  NextUtf8CodePoint(RawByteString(S), P);
  if P - 1 = Col then
    PrevCol := Start - 1
  else
    PrevCol := Col - 1;
end;

function NextCol(const S: string; Col: LongInt): LongInt;
var
  P: LongInt;
begin
  if Col >= Length(S) then
    Exit(Length(S));
  P := Col + 1;
  NextUtf8CodePoint(RawByteString(S), P);
  NextCol := P - 1;
end;

{ ---- позиції ---- }

function EditPos(Line, Col: LongInt): TEditPos;
begin
  EditPos.Line := Line;
  EditPos.Col := Col;
end;

function Before(const A, C: TEditPos): Boolean;
begin
  Before := (A.Line < C.Line) or ((A.Line = C.Line) and (A.Col < C.Col));
end;

function Same(const A, C: TEditPos): Boolean;
begin
  Same := (A.Line = C.Line) and (A.Col = C.Col);
end;

function Clamp(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  Clamp := P;
  if Clamp.Line < 0 then
    Clamp := EditPos(0, 0);
  if Clamp.Line > High(B.Lines) then
    Clamp := EditPos(High(B.Lines), Length(B.Lines[High(B.Lines)].Text));
  Clamp.Col := Snap(B.Lines[Clamp.Line].Text, Clamp.Col);
end;

function EditColumn(const B: TEditBuf; const P: TEditPos): LongInt;
var
  Q: TEditPos;
begin
  Q := Clamp(B, P);
  EditColumn := Q.Col;
end;

function EditPosAtColumn(const B: TEditBuf; Line, Column: LongInt): TEditPos;
begin
  EditPosAtColumn := Clamp(B, EditPos(Line, 0));
  if (Line < 0) or (Line > High(B.Lines)) then
    Exit;
  if Column < 0 then
    Column := 0;
  if Column > Length(B.Lines[Line].Text) then
    Column := Length(B.Lines[Line].Text);
  EditPosAtColumn.Col := Snap(B.Lines[Line].Text, Column);
end;

{ ---- розбиття тексту ---- }

{ Ділить за LF; CR перед LF це кінець CRLF. Останній шматок кінця не має. }
function Split(const Text: string): TEditLines;
var
  I, Start, N, Len: LongInt;
begin
  N := 1;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
      Inc(N);
  Split := nil;
  SetLength(Split, N);
  N := 0;
  Start := 1;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
    begin
      Len := I - Start;
      Split[N].Crlf := (Len > 0) and (Text[I - 1] = #13);
      if Split[N].Crlf then
        Dec(Len);
      Split[N].Text := Copy(Text, Start, Len);
      Inc(N);
      Start := I + 1;
    end;
  Split[N].Text := Copy(Text, Start, Length(Text) - Start + 1);
  Split[N].Crlf := False;
end;

{ Складає рядки в один текст; Lf = True ставить усюди LF. Один прохід: великий файл. }
function Join(const L: TEditLines; Lf: Boolean): string;
var
  I, N, P: LongInt;

  procedure Put(const S: string);
  begin
    if S <> '' then
    begin
      Move(S[1], Join[P], Length(S));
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
  Join := '';
  SetLength(Join, N);
  P := 1;
  for I := 0 to High(L) do
  begin
    Put(L[I].Text);
    if I < High(L) then
      if L[I].Crlf and not Lf then Put(#13#10) else Put(#10);
  end;
end;

{ ---- заміна проміжку ---- }

function Extract(const B: TEditBuf; const A, C: TEditPos): TEditLines;
var
  I, N: LongInt;
begin
  N := C.Line - A.Line + 1;
  Extract := nil;
  SetLength(Extract, N);
  for I := 0 to N - 1 do
    Extract[I] := B.Lines[A.Line + I];
  Extract[N - 1].Text := Copy(Extract[N - 1].Text, 1, C.Col);
  Delete(Extract[0].Text, 1, A.Col);
  Extract[N - 1].Crlf := False;
end;

{ Кінець шматка New, вставленого в позицію A. }
function EndOf(const A: TEditPos; const New: TEditLines): TEditPos;
begin
  EndOf.Line := A.Line + High(New);
  if High(New) = 0 then
    EndOf.Col := A.Col + Length(New[0].Text)
  else
    EndOf.Col := Length(New[High(New)].Text);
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

{ Заміна з записом в історію; курсор стає за вставленим. }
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
      { нове слово після пропуску це окремий крок }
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
      B.SavedId := -1;      { початковий стан уже не відновити скасуванням }
  end;
  if B.OpCount >= Length(B.Ops) then
    SetLength(B.Ops, B.OpCount * 2 + 16);
  B.Ops[B.OpCount] := Op;
  Inc(B.OpCount);
end;

{ ---- вміст ---- }

procedure EditInit(var B: TEditBuf);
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
  EditGetText := Join(B.Lines, False);
end;

function EditLineCount(const B: TEditBuf): LongInt;
begin
  EditLineCount := Length(B.Lines);
end;

function EditLineText(const B: TEditBuf; Line: LongInt): string;
begin
  if (Line < 0) or (Line > High(B.Lines)) then
    Exit('');
  EditLineText := B.Lines[Line].Text;
end;

{ ---- курсор і виділення ---- }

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

procedure SelectionBounds(const B: TEditBuf; var A, C: TEditPos);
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
  EditHasSelection := not Same(B.Cursor, B.Anchor);
end;

function EditSelectedText(const B: TEditBuf): string;
var
  A, C: TEditPos;
begin
  SelectionBounds(B, A, C);
  EditSelectedText := Join(Extract(B, A, C), True);
end;

function LeftOf(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  if P.Col > 0 then
    LeftOf := EditPos(P.Line, PrevCol(B.Lines[P.Line].Text, P.Col))
  else if P.Line > 0 then
    LeftOf := EditPos(P.Line - 1, Length(B.Lines[P.Line - 1].Text))
  else
    LeftOf := P;
end;

function RightOf(const B: TEditBuf; const P: TEditPos): TEditPos;
begin
  if P.Col < Length(B.Lines[P.Line].Text) then
    RightOf := EditPos(P.Line, NextCol(B.Lines[P.Line].Text, P.Col))
  else if P.Line < High(B.Lines) then
    RightOf := EditPos(P.Line + 1, 0)
  else
    RightOf := P;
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
  { спершу до першого непробільного, вдруге на самий початок }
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

function WordCodePoint(CodePoint: LongInt): Boolean;
begin
  WordCodePoint := ((CodePoint >= Ord('A')) and (CodePoint <= Ord('Z'))) or
    ((CodePoint >= Ord('a')) and (CodePoint <= Ord('z'))) or
    ((CodePoint >= Ord('0')) and (CodePoint <= Ord('9'))) or
    (CodePoint = Ord('_')) or
    ((CodePoint >= $0400) and (CodePoint <= $045F)) or
    ((CodePoint = $0490) or (CodePoint = $0491));
end;

function CodePointAt(const S: string; Col: LongInt): LongInt;
var
  P: LongInt;
begin
  P := Col + 1;
  CodePointAt := NextUtf8CodePoint(RawByteString(S), P);
end;

function CodePointBefore(const S: string; Col: LongInt): LongInt;
var
  P, Start: LongInt;
begin
  if Col <= 0 then
    Exit(-1);
  Start := PrevCol(S, Col);
  P := Start + 1;
  CodePointBefore := NextUtf8CodePoint(RawByteString(S), P);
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
    while (P.Col > 0) and not WordCodePoint(CodePointBefore(S, P.Col)) do
      P.Col := PrevCol(S, P.Col);
    while (P.Col > 0) and WordCodePoint(CodePointBefore(S, P.Col)) do
      P.Col := PrevCol(S, P.Col);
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
    while (P.Col < Length(S)) and WordCodePoint(CodePointAt(S, P.Col)) do
      P.Col := NextCol(S, P.Col);
    while (P.Col < Length(S)) and not WordCodePoint(CodePointAt(S, P.Col)) do
      P.Col := NextCol(S, P.Col);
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

{ ---- зміни ---- }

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
  EditUndo := B.OpCount > 0;
  if not EditUndo then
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
  EditRedo := B.RedoCount > 0;
  if not EditRedo then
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
    TopId := 0
  else
    TopId := B.Ops[B.OpCount - 1].Id;
end;

function EditModified(const B: TEditBuf): Boolean;
begin
  EditModified := TopId(B) <> B.SavedId;
end;

procedure EditMarkSaved(var B: TEditBuf);
begin
  B.SavedId := TopId(B);
  B.Sealed := True;
end;

{ ---- пошук ---- }

{ Зводить підтримані UTF-8 великі літери до малих без зміни байтової довжини. }
function Fold(const S: RawByteString): RawByteString;
var
  Start, P, CodePoint: LongInt;
begin
  Fold := S;
  UniqueString(Fold);
  P := 1;
  while P <= Length(Fold) do
  begin
    Start := P;
    CodePoint := NextUtf8CodePoint(Fold, P);
    if (CodePoint >= Ord('A')) and (CodePoint <= Ord('Z')) then
      Fold[Start] := AnsiChar(CodePoint + 32)
    else if (CodePoint >= $0410) and (CodePoint <= $041F) then
      Fold[Start + 1] := AnsiChar(Ord(Fold[Start + 1]) + $20)
    else if (CodePoint >= $0420) and (CodePoint <= $042F) then
    begin
      Fold[Start] := AnsiChar(Ord(Fold[Start]) + 1);
      Fold[Start + 1] := AnsiChar(Ord(Fold[Start + 1]) - $20);
    end
    else if (CodePoint >= $0400) and (CodePoint <= $040F) then
    begin
      Fold[Start] := AnsiChar(Ord(Fold[Start]) + 1);
      Fold[Start + 1] := AnsiChar(Ord(Fold[Start + 1]) + $10);
    end
    else if CodePoint = $0490 then
      Fold[Start + 1] := AnsiChar(Ord(Fold[Start + 1]) + 1);
  end;
end;

function EditFind(var B: TEditBuf; const Needle: string; MatchCase, Backward: Boolean): Boolean;
var
  A, C, From: TEditPos;
  N, Hay: RawByteString;
  Step, Line, Col, Found, P: LongInt;
begin
  EditFind := False;
  if (Needle = '') or (Pos(#10, Needle) > 0) then
    Exit;
  if MatchCase then N := RawByteString(Needle) else N := Fold(RawByteString(Needle));
  SelectionBounds(B, A, C);
  if Backward then From := A else From := C;
  { на останньому кроці знову рядок, з якого почали: його друга частина }
  for Step := 0 to Length(B.Lines) do
  begin
    if Backward then
      Line := (From.Line - Step + 2 * Length(B.Lines)) mod Length(B.Lines)
    else
      Line := (From.Line + Step) mod Length(B.Lines);
    if MatchCase then
      Hay := RawByteString(B.Lines[Line].Text)
    else
      Hay := Fold(RawByteString(B.Lines[Line].Text));
    Found := -1;
    if Backward then
    begin
      { останнє входження, що кінчається не пізніше межі }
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
