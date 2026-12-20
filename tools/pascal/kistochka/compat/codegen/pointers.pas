{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program pointers;
type
  PInt = ^LongInt;
  TRec = record A: Byte; B: LongInt; end;
  PRec = ^TRec;
var
  I, J, Sum: LongInt;
  P, Q: PInt;
  R: TRec;
  PR: PRec;
  Arr: array[1..4] of LongInt;
  PA: ^LongInt;
procedure SetTo(Target: PInt; V: LongInt);
begin
  Target^ := V;
end;
function Pick(First, Second: PInt; UseFirst: Boolean): PInt;
begin
  if UseFirst then Pick := First else Pick := Second;
end;
begin
  Sum := 0;
  I := 5; J := 9;
  P := @I; Q := @J;
  P^ := P^ + 1;
  Sum := Sum + I;                                   { 6 }
  SetTo(Q, 20);
  Sum := Sum + J;                                   { 20 }
  P := Pick(P, Q, False); P^ := 1; P := @I;
  Sum := Sum + J;                                   { 1 }
  PR := @R;
  PR^.A := 3; PR^.B := 40;
  Sum := Sum + R.A + R.B;                           { 43 }
  Arr[3] := 7;
  PA := @Arr[3];
  PA^ := PA^ * 2;
  Sum := Sum + Arr[3];                              { 14 }
  if P <> nil then Sum := Sum + 1;
  P := nil;
  if P = nil then Sum := Sum + 2;
  if @I = Pick(@I, @J, True) then Sum := Sum + 4;
  Inc(PR^.B, 5);
  Sum := Sum + R.B;                                 { 45 }
  Halt(Sum);
end.
