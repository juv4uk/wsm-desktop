{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Процедурні типи: змінна, параметр, @підпрограма, nil, виклик через змінну. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_proctypes;
type
  TBinary = function(A, B: LongInt): LongInt;
  TAction = procedure(var X: LongInt; Step: LongInt);
  TMapper = function(Phys: QWord; Length: LongWord): PByte;

var
  Hook: TBinary;
  Total: LongInt;
  Buffer: array[0..7] of Byte;

function Add(A, B: LongInt): LongInt;
begin
  Result := A + B;
end;

function Mul(A, B: LongInt): LongInt;
begin
  Result := A * B;
end;

procedure Bump(var X: LongInt; Step: LongInt);
begin
  X := X + Step;
end;

function Map(Phys: QWord; Length: LongWord): PByte;
begin
  Result := @Buffer[0];
  Buffer[0] := Length;
end;

function Fold(F: TBinary; N: LongInt): LongInt;
var
  I, S: LongInt;
begin
  S := 0;
  for I := 1 to N do
    S := F(S, I);
  Result := S;
end;

procedure Apply(Act: TAction; var V: LongInt);
begin
  Act(V, 5);
  Act(V, 6);
end;

function ViaMapper(M: TMapper): LongInt;
var
  P: PByte;
begin
  P := M(0, 9);
  Result := P^;
end;

begin
  Hook := nil;
  if Hook <> nil then Halt(1);
  Hook := @Add;
  if Hook = nil then Halt(2);
  if Hook(3, 4) <> 7 then Halt(3);
  Hook := @Mul;
  if Hook(3, 4) <> 12 then Halt(4);
  if Fold(@Add, 4) <> 10 then Halt(5);
  Total := 1;
  Apply(@Bump, Total);
  if Total <> 12 then Halt(6);
  if ViaMapper(@Map) <> 9 then Halt(7);
  Halt(40);
end.
