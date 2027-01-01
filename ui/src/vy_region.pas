{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Області відсікання (віха M1, #948).

  Область — набір прямокутників, що не перетинаються. Прямокутник напіввідкритий:
  [L,R) x [T,B). Зберігання фіксоване: ядровий target не потребує heap для
  малювання. На межі місткості область переходить у консервативний режим:
  зайві пікселі можуть перемалюватися, але жоден потрібний піксель не губиться.
}
unit vy_region;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  RegionMaxRects = 128;

type
  TRect = record
    L, T, R, B: LongInt;
  end;

  TRegion = record
    Count: LongInt;
    Overflow: Boolean;
    Items: array[0..RegionMaxRects - 1] of TRect;
  end;

function MakeRect(AL, AT, AR, AB: LongInt): TRect;
function RectIsEmpty(const A: TRect): Boolean;
function RectIntersect(const A, B: TRect): TRect;
function RectContains(const A: TRect; X, Y: LongInt): Boolean;

procedure RgnClear(var R: TRegion);
procedure RgnAddRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRect(var R: TRegion; const A: TRect);
procedure RgnSubtractRegion(var R: TRegion; const S: TRegion);
procedure RgnIntersectRect(var R: TRegion; const A: TRect);
function RgnContains(const R: TRegion; X, Y: LongInt): Boolean;
function RgnArea(const R: TRegion): Int64;
function RgnIsEmpty(const R: TRegion): Boolean;
function RgnOverflowed(const R: TRegion): Boolean;
function RgnBounds(const R: TRegion): TRect;
procedure RgnOffset(var R: TRegion; DX, DY: LongInt);
procedure RgnUnionRegion(var R: TRegion; const S: TRegion);
procedure RgnIntersectRegion(var R: TRegion; const S: TRegion);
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
  R.Count := 0;
  R.Overflow := False;
end;

function Push(var R: TRegion; const A: TRect): Boolean;
begin
  Push := True;
  if RectIsEmpty(A) then
    Exit;
  if R.Count >= RegionMaxRects then
  begin
    Push := False;
    Exit;
  end;
  R.Items[R.Count] := A;
  Inc(R.Count);
end;

function RectBoundsUnion(const A, B: TRect): TRect;
begin
  if RectIsEmpty(A) then
    Exit(B);
  if RectIsEmpty(B) then
    Exit(A);
  RectBoundsUnion.L := A.L;
  if B.L < RectBoundsUnion.L then RectBoundsUnion.L := B.L;
  RectBoundsUnion.T := A.T;
  if B.T < RectBoundsUnion.T then RectBoundsUnion.T := B.T;
  RectBoundsUnion.R := A.R;
  if B.R > RectBoundsUnion.R then RectBoundsUnion.R := B.R;
  RectBoundsUnion.B := A.B;
  if B.B > RectBoundsUnion.B then RectBoundsUnion.B := B.B;
end;

procedure RgnCollapseToBounds(var R: TRegion; const Bounds: TRect);
begin
  RgnClear(R);
  R.Overflow := True;
  if not RectIsEmpty(Bounds) then
    Push(R, Bounds);
end;

function TrySubtractRect(var R: TRegion; const A: TRect): Boolean;
var
  Out: TRegion;
  I: LongInt;
  Q, X: TRect;
begin
  TrySubtractRect := False;
  RgnClear(Out);
  Out.Overflow := R.Overflow;
  for I := 0 to R.Count - 1 do
  begin
    Q := R.Items[I];
    X := RectIntersect(Q, A);
    if RectIsEmpty(X) then
    begin
      if not Push(Out, Q) then
        Exit;
    end
    else
    begin
      if not Push(Out, MakeRect(Q.L, Q.T, Q.R, X.T)) then Exit;
      if not Push(Out, MakeRect(Q.L, X.B, Q.R, Q.B)) then Exit;
      if not Push(Out, MakeRect(Q.L, X.T, X.L, X.B)) then Exit;
      if not Push(Out, MakeRect(X.R, X.T, Q.R, X.B)) then Exit;
    end;
  end;
  R := Out;
  TrySubtractRect := True;
end;

procedure RgnSubtractRect(var R: TRegion; const A: TRect);
begin
  if not TrySubtractRect(R, A) then
    R.Overflow := True;
end;

procedure RgnAddRect(var R: TRegion; const A: TRect);
var
  Original, Work: TRegion;
  Bounds: TRect;
begin
  if RectIsEmpty(A) then
    Exit;
  Original := R;
  Work := R;
  if not TrySubtractRect(Work, A) or not Push(Work, A) then
  begin
    Bounds := RectBoundsUnion(RgnBounds(Original), A);
    RgnCollapseToBounds(R, Bounds);
    Exit;
  end;
  Work.Overflow := Original.Overflow;
  R := Work;
end;

procedure RgnSubtractRegion(var R: TRegion; const S: TRegion);
var
  I: LongInt;
begin
  { Невідомі зайві пікселі в S не можна віднімати: це могло б приховати
    потрібний вміст. Лишаємо R як консервативну надмножину. }
  if S.Overflow then
  begin
    R.Overflow := True;
    Exit;
  end;
  for I := 0 to S.Count - 1 do
    RgnSubtractRect(R, S.Items[I]);
end;

procedure RgnIntersectRect(var R: TRegion; const A: TRect);
var
  Out: TRegion;
  I: LongInt;
begin
  if RectIsEmpty(A) then
  begin
    RgnClear(R);
    Exit;
  end;
  RgnClear(Out);
  Out.Overflow := R.Overflow;
  for I := 0 to R.Count - 1 do
    if not Push(Out, RectIntersect(R.Items[I], A)) then
    begin
      RgnCollapseToBounds(R, RectIntersect(RgnBounds(R), A));
      Exit;
    end;
  R := Out;
end;

function RgnContains(const R: TRegion; X, Y: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := 0 to R.Count - 1 do
    if RectContains(R.Items[I], X, Y) then
      Exit(True);
  RgnContains := False;
end;

function RgnArea(const R: TRegion): Int64;
var
  I: LongInt;
begin
  RgnArea := 0;
  for I := 0 to R.Count - 1 do
    RgnArea := RgnArea + Int64(R.Items[I].R - R.Items[I].L) *
      (R.Items[I].B - R.Items[I].T);
end;

function RgnIsEmpty(const R: TRegion): Boolean;
begin
  RgnIsEmpty := R.Count = 0;
end;

function RgnOverflowed(const R: TRegion): Boolean;
begin
  RgnOverflowed := R.Overflow;
end;

function RgnBounds(const R: TRegion): TRect;
var
  I: LongInt;
begin
  if R.Count = 0 then
    Exit(MakeRect(0, 0, 0, 0));
  RgnBounds := R.Items[0];
  for I := 1 to R.Count - 1 do
  begin
    if R.Items[I].L < RgnBounds.L then RgnBounds.L := R.Items[I].L;
    if R.Items[I].T < RgnBounds.T then RgnBounds.T := R.Items[I].T;
    if R.Items[I].R > RgnBounds.R then RgnBounds.R := R.Items[I].R;
    if R.Items[I].B > RgnBounds.B then RgnBounds.B := R.Items[I].B;
  end;
end;

procedure RgnOffset(var R: TRegion; DX, DY: LongInt);
var
  I: LongInt;
begin
  for I := 0 to R.Count - 1 do
  begin
    Inc(R.Items[I].L, DX); Inc(R.Items[I].R, DX);
    Inc(R.Items[I].T, DY); Inc(R.Items[I].B, DY);
  end;
end;

procedure RgnUnionRegion(var R: TRegion; const S: TRegion);
var
  I: LongInt;
  Bounds: TRect;
begin
  if S.Count = 0 then
    Exit;
  if S.Overflow then
  begin
    Bounds := RectBoundsUnion(RgnBounds(R), RgnBounds(S));
    RgnCollapseToBounds(R, Bounds);
    Exit;
  end;
  for I := 0 to S.Count - 1 do
    RgnAddRect(R, S.Items[I]);
end;

procedure RgnIntersectRegion(var R: TRegion; const S: TRegion);
var
  Out, Piece: TRegion;
  I, J: LongInt;
  Bounds: TRect;
begin
  if (R.Count = 0) or (S.Count = 0) then
  begin
    RgnClear(R);
    Exit;
  end;
  if R.Overflow or S.Overflow then
  begin
    Bounds := RectIntersect(RgnBounds(R), RgnBounds(S));
    RgnCollapseToBounds(R, Bounds);
    Exit;
  end;
  RgnClear(Out);
  for J := 0 to S.Count - 1 do
  begin
    Piece := R;
    RgnIntersectRect(Piece, S.Items[J]);
    for I := 0 to Piece.Count - 1 do
      if not Push(Out, Piece.Items[I]) then
      begin
        Bounds := RectIntersect(RgnBounds(R), RgnBounds(S));
        RgnCollapseToBounds(R, Bounds);
        Exit;
      end;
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
    while I < R.Count do
    begin
      J := I + 1;
      while J < R.Count do
      begin
        if (R.Items[I].L = R.Items[J].L) and
           (R.Items[I].R = R.Items[J].R) and
           ((R.Items[I].B = R.Items[J].T) or
            (R.Items[J].B = R.Items[I].T)) then
        begin
          if R.Items[J].T < R.Items[I].T then R.Items[I].T := R.Items[J].T;
          if R.Items[J].B > R.Items[I].B then R.Items[I].B := R.Items[J].B;
        end
        else if (R.Items[I].T = R.Items[J].T) and
                (R.Items[I].B = R.Items[J].B) and
                ((R.Items[I].R = R.Items[J].L) or
                 (R.Items[J].R = R.Items[I].L)) then
        begin
          if R.Items[J].L < R.Items[I].L then R.Items[I].L := R.Items[J].L;
          if R.Items[J].R > R.Items[I].R then R.Items[I].R := R.Items[J].R;
        end
        else
        begin
          Inc(J);
          Continue;
        end;
        R.Items[J] := R.Items[R.Count - 1];
        Dec(R.Count);
        Changed := True;
      end;
      Inc(I);
    end;
  until not Changed;
end;

end.
