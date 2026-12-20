{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program procedures;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  Total, A, B: LongInt;

procedure Add(const Amount: LongInt);
begin
  Total := Total + Amount
end;

procedure Swap(var X, Y: LongInt);
var
  Old: LongInt;
begin
  Old := X;
  X := Y;
  Y := Old
end;

procedure Order(var Low, High: LongInt);
begin
  if Low <= High then Exit;
  Swap(Low, High)
end;

procedure Digits(A, B, C: LongInt; var Value: LongInt);
var
  Total: LongInt;
begin
  { Локальна Total затуляє глобальну. }
  Total := A * 100 + B * 10 + C;
  A := 0;
  Value := Total
end;

procedure Nothing;
begin
end;

begin
  A := 9;
  B := 4;
  Order(A, B);
  if A <> 4 then Halt(1);
  if B <> 9 then Halt(2);
  Add(A);
  Add(B * 2);
  if Total <> 22 then Halt(3);
  Digits(1, 2, 3, A);
  if A <> 123 then Halt(4);
  Digits(A, B, B, B);
  if B <> 12399 then Halt(5);
  Nothing;
  Nothing();
  Halt(Total)
end.
