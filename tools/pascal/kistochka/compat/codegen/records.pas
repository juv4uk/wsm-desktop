{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program records;
type
  TPoint = record X, Y: LongInt; end;
  TMixed = record
    Flag: Boolean;
    Count: Int64;
    Tag: Byte;
    Mid: Word;
    Pos: TPoint;
    Name: array[0..3] of Char;
  end;
var
  P, Q: TPoint;
  M: TMixed;
  L: array[1..3] of TPoint;
  I, Sum: LongInt;
procedure Move(var T: TPoint; DX, DY: LongInt);
begin
  T.X := T.X + DX;
  T.Y := T.Y + DY;
end;
begin
  Sum := 0;
  P.X := 3; P.Y := 4;
  Q := P;
  Q.X := 10;
  Sum := Sum + P.X + Q.X;                            { 13 }
  Move(P, 1, 2);
  Sum := Sum + P.X * P.Y;                            { 4 * 6 = 24 }
  M.Flag := True; M.Count := 100; M.Tag := 7; M.Mid := 300;
  M.Pos := Q; M.Name[2] := 'z';
  if M.Flag and (M.Name[2] = 'z') then Sum := Sum + 1;
  Sum := Sum + M.Tag + M.Pos.X;                      { 7 + 10 }
  for I := 1 to 3 do begin L[I].X := I; L[I].Y := I * 2; end;
  Move(L[2], 10, 10);
  Sum := Sum + L[2].X + L[2].Y + L[3].Y;             { 12 + 14 + 6 }
  Sum := Sum + SizeOf(TPoint) + SizeOf(TMixed);
  Halt(Sum mod 256);
end.
