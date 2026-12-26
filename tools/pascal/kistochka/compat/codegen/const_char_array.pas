{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program const_char_array;

{$mode fpc}{$CODEPAGE UTF8}

const
  Hex: array[0..15] of Char = '0123456789ABCDEF';

var
  I: LongInt;
  S: string;

procedure Local(N: LongInt);
const
  Marks: array[1..4] of Char = 'wsm!';
begin
  WriteLn(Marks[N]);
end;

begin
  S := 'Boot' + Hex[10] + Hex[0];
  WriteLn(S);
  for I := 0 to 15 do
    Write(Hex[I]);
  WriteLn;
  Local(1);
  Local(4);
end.
