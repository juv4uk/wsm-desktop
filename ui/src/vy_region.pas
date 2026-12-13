{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Області відсікання (віха M1, #948).

  Область це набір прямокутників, що не перетинаються. Прямокутник напіввідкритий:
  [L,R) x [T,B). Усі операції цілочислові. Ідея «видима область вікна = його
  прямокутник мінус вікна попереду» описана власними словами за вивченням
  класичних систем; код написано з нуля.
}
unit vy_region;

{$mode objfpc}{$H+}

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

implementation

function MakeRect(AL, AT, AR, AB: LongInt): TRect;
begin
  Result.L := AL; Result.T := AT; Result.R := AR; Result.B := AB;
end;

function RectIsEmpty(const A: TRect): Boolean;
begin
  Result := (A.R <= A.L) or (A.B <= A.T);
end;

function RectIntersect(const A, B: TRect): TRect;
begin
  Result.L := A.L; if B.L > Result.L then Result.L := B.L;
  Result.T := A.T; if B.T > Result.T then Result.T := B.T;
  Result.R := A.R; if B.R < Result.R then Result.R := B.R;
  Result.B := A.B; if B.B < Result.B then Result.B := B.B;
end;

function RectContains(const A: TRect; X, Y: LongInt): Boolean;
begin
  Result := (X >= A.L) and (X < A.R) and (Y >= A.T) and (Y < A.B);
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
  Result := False;
end;

function RgnArea(const R: TRegion): Int64;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(R) do
    Result := Result + Int64(R[I].R - R[I].L) * (R[I].B - R[I].T);
end;

function RgnIsEmpty(const R: TRegion): Boolean;
begin
  Result := Length(R) = 0;
end;

end.
