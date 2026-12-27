{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Області відсікання (віха M1, #948).

  Область це набір прямокутників, що не перетинаються. Прямокутник напіввідкритий:
  [L,R) x [T,B). Усі операції цілочислові. Ідея "видима область вікна = його
  прямокутник мінус вікна попереду" описана власними словами за вивченням
  класичних систем; код написано з нуля.
}
unit vy_region;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

type
  TRect = record
    L, T, R, B: LongInt;
  end;
  TRegion = array of TRect;

function MakeRect(AL, AT, AR, AB: LongInt): TRect;
function RectIsEmpty(const A: TRect): Boolean;
function RectIntersect(const A, B: TRect): TRect;
function RectContains(const A: TRect; X, Y: LongInt): Boolean;

procedure RgnClear(var R: TRegion);
{ Об'єднання: поверх уже наявного, без дублювання пікселів. }
procedure RgnAddRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRegion(var R: TRegion; const S: TRegion);
procedure RgnIntersectRect(var R: TRegion; const A: TRect);
function RgnContains(const R: TRegion; X, Y: LongInt): Boolean;
function RgnArea(const R: TRegion): Int64;
function RgnIsEmpty(const R: TRegion): Boolean;
{ Описаний прямокутник області; порожній (0,0,0,0) для порожньої. }
function RgnBounds(const R: TRegion): TRect;
procedure RgnOffset(var R: TRegion; DX, DY: LongInt);
{ Об'єднання з областю S (пікселі, що вже є, не дублюються). }
procedure RgnUnionRegion(var R: TRegion; const S: TRegion);
{ Перетин із областю S. }
procedure RgnIntersectRegion(var R: TRegion; const S: TRegion);
{ Зливає прилеглі прямокутники однакової ширини чи висоти: ті самі пікселі, менше шматків.
  Після багатьох віднімань область розпадається на дрібні смуги, а відсікання коштує
  стільки, скільки шматків. }
procedure RgnCoalesce(var R: TRegion);

implementation

function MakeRect(AL, AT, AR, AB: LongInt): TRect;
begin
  MakeRect.L := AL; MakeRect.T := AT; MakeRect.R := AR; MakeRect.B := AB;
end;

function RectIsEmpty(const A: TRect): Boolean;
begin
  RectIsEmpty := (A.R <= A.L) or (A.B <= A.T);
end;

function RectIntersect(const A, B: TRect): TRect;
begin
  RectIntersect.L := A.L; if B.L > RectIntersect.L then RectIntersect.L := B.L;
  RectIntersect.T := A.T; if B.T > RectIntersect.T then RectIntersect.T := B.T;
  RectIntersect.R := A.R; if B.R < RectIntersect.R then RectIntersect.R := B.R;
  RectIntersect.B := A.B; if B.B < RectIntersect.B then RectIntersect.B := B.B;
end;

function RectContains(const A: TRect; X, Y: LongInt): Boolean;
begin
  RectContains := (X >= A.L) and (X < A.R) and (Y >= A.T) and (Y < A.B);
end;

procedure RgnClear(var R: TRegion);
begin
  SetLength(R, 0);
end;

procedure Push(var R: TRegion; const A: TRect);
begin
  if RectIsEmpty(A) then
    Exit;
  SetLength(R, Length(R) + 1);
  R[High(R)] := A;
end;

procedure RgnSubtractRect(var R: TRegion; const A: TRect);
var
  Out: TRegion;
  I: LongInt;
  Q, X: TRect;
begin
  SetLength(Out, 0);
  for I := 0 to High(R) do
  begin
    Q := R[I];
    X := RectIntersect(Q, A);
    if RectIsEmpty(X) then
      Push(Out, Q)
    else
    begin
      Push(Out, MakeRect(Q.L, Q.T, Q.R, X.T));   { зверху }
      Push(Out, MakeRect(Q.L, X.B, Q.R, Q.B));   { знизу }
      Push(Out, MakeRect(Q.L, X.T, X.L, X.B));   { ліворуч }
      Push(Out, MakeRect(X.R, X.T, Q.R, X.B));   { праворуч }
    end;
  end;
  R := Out;
end;

procedure RgnAddRect(var R: TRegion; const A: TRect);
begin
  if RectIsEmpty(A) then
    Exit;
  RgnSubtractRect(R, A);
  Push(R, A);
end;

procedure RgnSubtractRegion(var R: TRegion; const S: TRegion);
var
  I: LongInt;
begin
  for I := 0 to High(S) do
    RgnSubtractRect(R, S[I]);
end;

procedure RgnIntersectRect(var R: TRegion; const A: TRect);
var
  Out: TRegion;
  I: LongInt;
begin
  SetLength(Out, 0);
  for I := 0 to High(R) do
    Push(Out, RectIntersect(R[I], A));
  R := Out;
end;

function RgnContains(const R: TRegion; X, Y: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := 0 to High(R) do
    if RectContains(R[I], X, Y) then
      Exit(True);
  RgnContains := False;
end;

function RgnArea(const R: TRegion): Int64;
var
  I: LongInt;
begin
  RgnArea := 0;
  for I := 0 to High(R) do
    RgnArea := RgnArea + Int64(R[I].R - R[I].L) * (R[I].B - R[I].T);
end;

function RgnIsEmpty(const R: TRegion): Boolean;
begin
  RgnIsEmpty := Length(R) = 0;
end;

function RgnBounds(const R: TRegion): TRect;
var
  I: LongInt;
begin
  if Length(R) = 0 then
    Exit(MakeRect(0, 0, 0, 0));
  RgnBounds := R[0];
  for I := 1 to High(R) do
  begin
    if R[I].L < RgnBounds.L then RgnBounds.L := R[I].L;
    if R[I].T < RgnBounds.T then RgnBounds.T := R[I].T;
    if R[I].R > RgnBounds.R then RgnBounds.R := R[I].R;
    if R[I].B > RgnBounds.B then RgnBounds.B := R[I].B;
  end;
end;

procedure RgnOffset(var R: TRegion; DX, DY: LongInt);
var
  I: LongInt;
begin
  for I := 0 to High(R) do
  begin
    Inc(R[I].L, DX); Inc(R[I].R, DX);
    Inc(R[I].T, DY); Inc(R[I].B, DY);
  end;
end;

procedure RgnUnionRegion(var R: TRegion; const S: TRegion);
var
  I: LongInt;
begin
  for I := 0 to High(S) do
    RgnAddRect(R, S[I]);
end;

procedure RgnIntersectRegion(var R: TRegion; const S: TRegion);
var
  Out, Piece: TRegion;
  I, J: LongInt;
begin
  SetLength(Out, 0);
  { тестувати описаний прямокутник S швидко відсікає непотрібне }
  for J := 0 to High(S) do
  begin
    Piece := Copy(R, 0, Length(R));
    RgnIntersectRect(Piece, S[J]);
    for I := 0 to High(Piece) do
      Push(Out, Piece[I]);
  end;
  R := Out;
end;

procedure RgnCoalesce(var R: TRegion);
var
  I, J: LongInt;
  Changed: Boolean;
begin
  repeat
    Changed := False;
    I := 0;
    while I < Length(R) do
    begin
      J := I + 1;
      while J < Length(R) do
      begin
        if (R[I].L = R[J].L) and (R[I].R = R[J].R) and
           ((R[I].B = R[J].T) or (R[J].B = R[I].T)) then
        begin
          if R[J].T < R[I].T then R[I].T := R[J].T;
          if R[J].B > R[I].B then R[I].B := R[J].B;
        end
        else if (R[I].T = R[J].T) and (R[I].B = R[J].B) and
                ((R[I].R = R[J].L) or (R[J].R = R[I].L)) then
        begin
          if R[J].L < R[I].L then R[I].L := R[J].L;
          if R[J].R > R[I].R then R[I].R := R[J].R;
        end
        else
        begin
          Inc(J);
          Continue;
        end;
        R[J] := R[High(R)];
        SetLength(R, Length(R) - 1);
        Changed := True;
      end;
      Inc(I);
    end;
  until not Changed;
end;

end.
