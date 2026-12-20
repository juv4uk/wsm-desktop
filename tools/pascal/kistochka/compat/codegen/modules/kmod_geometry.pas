{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
unit kmod_geometry;

interface

uses kmod_counter;

type
  TPoint = record
    X, Y: LongInt;
  end;
  PPoint = ^TPoint;

procedure Shift(var P: TPoint; DX, DY: LongInt);
function Manhattan(var A, B: TPoint): LongInt;

implementation

function Abs1(V: LongInt): LongInt;
begin
  if V < 0 then Abs1 := -V else Abs1 := V;
end;

procedure Shift(var P: TPoint; DX, DY: LongInt);
begin
  P.X := P.X + DX;
  P.Y := P.Y + DY;
  Bump(1);
end;

function Manhattan(var A, B: TPoint): LongInt;
begin
  Manhattan := Abs1(A.X - B.X) + Abs1(A.Y - B.Y);
end;

end.
