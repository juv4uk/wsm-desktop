{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name_out;

var
  Name: ShortString;
  Expected: array[1..24] of Byte;
  I: LongInt;

begin
  IconName(0, Name);
  Expected[1] := 208;
  Expected[2] := 154;
  Expected[3] := 208;
  Expected[4] := 190;
  Expected[5] := 208;
  Expected[6] := 188;
  Expected[7] := 208;
  Expected[8] := 176;
  Expected[9] := 208;
  Expected[10] := 189;
  Expected[11] := 208;
  Expected[12] := 180;
  Expected[13] := 208;
  Expected[14] := 181;
  Expected[15] := 209;
  Expected[16] := 128;
  if Length(Name) <> 16 then Halt(1);
  for I := 1 to 16 do
    if Ord(Name[I]) <> Expected[I] then Halt(1);

  IconName(1, Name);
  Expected[1] := 208;
  Expected[2] := 157;
  Expected[3] := 208;
  Expected[4] := 176;
  Expected[5] := 208;
  Expected[6] := 187;
  Expected[7] := 208;
  Expected[8] := 176;
  Expected[9] := 209;
  Expected[10] := 136;
  Expected[11] := 209;
  Expected[12] := 130;
  Expected[13] := 209;
  Expected[14] := 131;
  Expected[15] := 208;
  Expected[16] := 178;
  Expected[17] := 208;
  Expected[18] := 176;
  Expected[19] := 208;
  Expected[20] := 189;
  Expected[21] := 208;
  Expected[22] := 189;
  Expected[23] := 209;
  Expected[24] := 143;
  if Length(Name) <> 24 then Halt(2);
  for I := 1 to 24 do
    if Ord(Name[I]) <> Expected[I] then Halt(2);

  IconName(2, Name);
  Expected[1] := 208;
  Expected[2] := 148;
  Expected[3] := 208;
  Expected[4] := 184;
  Expected[5] := 209;
  Expected[6] := 129;
  Expected[7] := 208;
  Expected[8] := 191;
  Expected[9] := 208;
  Expected[10] := 181;
  Expected[11] := 209;
  Expected[12] := 130;
  Expected[13] := 209;
  Expected[14] := 135;
  Expected[15] := 208;
  Expected[16] := 181;
  Expected[17] := 209;
  Expected[18] := 128;
  if Length(Name) <> 18 then Halt(3);
  for I := 1 to 18 do
    if Ord(Name[I]) <> Expected[I] then Halt(3);

  IconName(3, Name);
  Expected[1] := 208;
  Expected[2] := 151;
  Expected[3] := 208;
  Expected[4] := 181;
  Expected[5] := 209;
  Expected[6] := 128;
  Expected[7] := 208;
  Expected[8] := 189;
  Expected[9] := 208;
  Expected[10] := 190;
  if Length(Name) <> 10 then Halt(4);
  for I := 1 to 10 do
    if Ord(Name[I]) <> Expected[I] then Halt(4);

  IconName(4, Name);
  Expected[1] := 208;
  Expected[2] := 169;
  Expected[3] := 208;
  Expected[4] := 184;
  Expected[5] := 209;
  Expected[6] := 130;
  Expected[7] := 208;
  Expected[8] := 190;
  Expected[9] := 208;
  Expected[10] := 186;
  if Length(Name) <> 10 then Halt(5);
  for I := 1 to 10 do
    if Ord(Name[I]) <> Expected[I] then Halt(5);

  IconName(5, Name);
  Expected[1] := 208;
  Expected[2] := 134;
  Expected[3] := 208;
  Expected[4] := 189;
  Expected[5] := 209;
  Expected[6] := 129;
  Expected[7] := 209;
  Expected[8] := 130;
  Expected[9] := 208;
  Expected[10] := 176;
  Expected[11] := 208;
  Expected[12] := 187;
  Expected[13] := 209;
  Expected[14] := 143;
  Expected[15] := 209;
  Expected[16] := 130;
  Expected[17] := 208;
  Expected[18] := 190;
  Expected[19] := 209;
  Expected[20] := 128;
  if Length(Name) <> 20 then Halt(6);
  for I := 1 to 20 do
    if Ord(Name[I]) <> Expected[I] then Halt(6);

  IconName(6, Name);
  Expected[1] := 208;
  Expected[2] := 146;
  Expected[3] := 208;
  Expected[4] := 184;
  Expected[5] := 209;
  Expected[6] := 136;
  Expected[7] := 208;
  Expected[8] := 189;
  Expected[9] := 209;
  Expected[10] := 143;
  if Length(Name) <> 10 then Halt(7);
  for I := 1 to 10 do
    if Ord(Name[I]) <> Expected[I] then Halt(7);

  IconName(7, Name);
  if Length(Name) <> 0 then
    Halt(8);
  WriteLn('ShortString module output bytes: PASS');
end.
