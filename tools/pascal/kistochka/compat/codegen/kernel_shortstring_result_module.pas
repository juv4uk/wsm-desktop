{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name_out;

var
  Name: ShortString;
  Expected: array[1..24] of Byte;

procedure CheckName(const Value: ShortString; ExpectedLength, FailureCode: LongInt);
var
  I: LongInt;
begin
  if Length(Value) <> ExpectedLength then
    Halt(FailureCode);
  for I := 1 to ExpectedLength do
    if Ord(Value[I]) <> Expected[I] then
      Halt(FailureCode);
end;

begin
  IconName(0, Name);
  Expected[1] := $D0; Expected[2] := $9A;
  Expected[3] := $D0; Expected[4] := $BE;
  Expected[5] := $D0; Expected[6] := $BC;
  Expected[7] := $D0; Expected[8] := $B0;
  Expected[9] := $D0; Expected[10] := $BD;
  Expected[11] := $D0; Expected[12] := $B4;
  Expected[13] := $D0; Expected[14] := $B5;
  Expected[15] := $D1; Expected[16] := $80;
  CheckName(Name, 16, 1);

  IconName(1, Name);
  Expected[1] := $D0; Expected[2] := $9D;
  Expected[3] := $D0; Expected[4] := $B0;
  Expected[5] := $D0; Expected[6] := $BB;
  Expected[7] := $D0; Expected[8] := $B0;
  Expected[9] := $D1; Expected[10] := $88;
  Expected[11] := $D1; Expected[12] := $82;
  Expected[13] := $D1; Expected[14] := $83;
  Expected[15] := $D0; Expected[16] := $B2;
  Expected[17] := $D0; Expected[18] := $B0;
  Expected[19] := $D0; Expected[20] := $BD;
  Expected[21] := $D0; Expected[22] := $BD;
  Expected[23] := $D1; Expected[24] := $8F;
  CheckName(Name, 24, 2);

  IconName(2, Name);
  Expected[1] := $D0; Expected[2] := $94;
  Expected[3] := $D0; Expected[4] := $B8;
  Expected[5] := $D1; Expected[6] := $81;
  Expected[7] := $D0; Expected[8] := $BF;
  Expected[9] := $D0; Expected[10] := $B5;
  Expected[11] := $D1; Expected[12] := $82;
  Expected[13] := $D1; Expected[14] := $87;
  Expected[15] := $D0; Expected[16] := $B5;
  Expected[17] := $D1; Expected[18] := $80;
  CheckName(Name, 18, 3);

  IconName(3, Name);
  Expected[1] := $D0; Expected[2] := $97;
  Expected[3] := $D0; Expected[4] := $B5;
  Expected[5] := $D1; Expected[6] := $80;
  Expected[7] := $D0; Expected[8] := $BD;
  Expected[9] := $D0; Expected[10] := $BE;
  CheckName(Name, 10, 4);

  IconName(4, Name);
  Expected[1] := $D0; Expected[2] := $A9;
  Expected[3] := $D0; Expected[4] := $B8;
  Expected[5] := $D1; Expected[6] := $82;
  Expected[7] := $D0; Expected[8] := $BE;
  Expected[9] := $D0; Expected[10] := $BA;
  CheckName(Name, 10, 5);

  IconName(5, Name);
  Expected[1] := $D0; Expected[2] := $86;
  Expected[3] := $D0; Expected[4] := $BD;
  Expected[5] := $D1; Expected[6] := $81;
  Expected[7] := $D1; Expected[8] := $82;
  Expected[9] := $D0; Expected[10] := $B0;
  Expected[11] := $D0; Expected[12] := $BB;
  Expected[13] := $D1; Expected[14] := $8F;
  Expected[15] := $D1; Expected[16] := $82;
  Expected[17] := $D0; Expected[18] := $BE;
  Expected[19] := $D1; Expected[20] := $80;
  CheckName(Name, 20, 6);

  IconName(6, Name);
  Expected[1] := $D0; Expected[2] := $92;
  Expected[3] := $D0; Expected[4] := $B8;
  Expected[5] := $D1; Expected[6] := $88;
  Expected[7] := $D0; Expected[8] := $BD;
  Expected[9] := $D1; Expected[10] := $8F;
  CheckName(Name, 10, 7);

  IconName(7, Name);
  if Length(Name) <> 0 then
    Halt(8);
  WriteLn('ShortString module output bytes: PASS');
end.
