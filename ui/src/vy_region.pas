{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Област╕ в╕дс╕кання (в╕ха M1, #948).

  Область це наб╕р прямокутник╕в, що не перетинаються. Прямокутник нап╕вв╕дкритий:
  [L,R) x [T,B). Ус╕ операц╕╖ ц╕лочислов╕. ╤дея "видима область в╕кна = його
  прямокутник м╕нус в╕кна попереду" описана власними словами за вивченням
  класичних систем; код написано з нуля.
}
unit vy_region;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
{ Об'╓днання: поверх уже наявного, без дублювання п╕ксел╕в. }
procedure RgnAddRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRegion(var R: TRegion; const S: TRegion);
procedure RgnIntersectRect(var R: TRegion; const A: TRect);
function RgnContains(const R: TRegion; X, Y: LongInt): Boolean;
function RgnArea(const R: TRegion): Int64;
function RgnIsEmpty(const R: TRegion): Boolean;
{ Описаний прямокутник област╕; порожн╕й (0,0,0,0) для порожньо╖. }
function RgnBounds(const R: TRegion): TRect;
procedure RgnOffset(var R: TRegion; DX, DY: LongInt);
{ Об'╓днання з областю S (п╕ксел╕, що вже ╓, не дублюються). }
procedure RgnUnionRegion(var R: TRegion; const S: TRegion);
{ Перетин ╕з областю S. }
procedure RgnIntersectRegion(var R: TRegion; const S: TRegion);
{ Злива╓ прилегл╕ прямокутники однаково╖ ширини чи висоти: т╕ сам╕ п╕ксел╕, менше шматк╕в.
  П╕сля багатьох в╕дн╕мань область розпада╓ться на др╕бн╕ смуги, а в╕дс╕кання кошту╓
  ст╕льки, ск╕льки шматк╕в. }
procedure RgnCoalesce(var R: TRegion);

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
      Push(Out, MakeRect(Q.L, X.T, X.L, X.B));   { л╕воруч }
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

function RgnBounds(const R: TRegion): TRect;
var
  I: LongInt;
begin
  if Length(R) = 0 then
    Exit(MakeRect(0, 0, 0, 0));
  Result := R[0];
  for I := 1 to High(R) do
  begin
    if R[I].L < Result.L then Result.L := R[I].L;
    if R[I].T < Result.T then Result.T := R[I].T;
    if R[I].R > Result.R then Result.R := R[I].R;
    if R[I].B > Result.B then Result.B := R[I].B;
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
  { тестувати описаний прямокутник S швидко в╕дс╕ка╓ непотр╕бне }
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
