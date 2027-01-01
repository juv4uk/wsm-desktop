{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_icon_char_buffer;

const
  IconSize = 32;
  IconCount = 7;

var
  ThemeArt: array[0..IconCount * IconSize * IconSize - 1] of Char;

begin
  ThemeArt[0] := '#';
  ThemeArt[4096] := 'X';
  ThemeArt[IconCount * IconSize * IconSize - 1] := '.';

  if ThemeArt[0] <> '#' then Halt(1);
  if ThemeArt[4096] <> 'X' then Halt(2);
  if ThemeArt[7167] <> '.' then Halt(3);
  if ThemeArt[1] <> #0 then Halt(4);

  WriteLn('flat icon Char buffer 7168: PASS');
end.
