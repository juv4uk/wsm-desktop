{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program user_shadows_intrinsic;

{ Власна підпрограма затінює однойменну вбудовану. Раніше Кісточка мовчки
  викликала вбудовану, і програма рахувала інше, ніж під FPC. }

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

var
  Filled: LongInt;

procedure FillChar(var A: LongInt; B, C: LongInt);
begin
  A := B + C;
end;

function Low(A: LongInt): LongInt;
begin
  Low := A + 1;
end;

function High(A: LongInt): LongInt;
begin
  High := A + 2;
end;

function Length(A: LongInt): LongInt;
begin
  Length := A + 3;
end;

function Assigned(A: LongInt): LongInt;
begin
  Assigned := A + 4;
end;

function Copy(A: LongInt): LongInt;
begin
  Copy := A + 5;
end;

function ParamCount: LongInt;
begin
  ParamCount := 7;
end;

begin
  Filled := 0;
  FillChar(Filled, 4, 5);
  Halt(Filled + Low(1) + High(1) + Length(1) + Assigned(1) + Copy(1) + ParamCount);
end.
