{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF-8 literals must reach the generated image byte for byte.
  PChar is byte-oriented here: verify the UTF-8 representation explicitly. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_koi8u_literal;

const
  Name: PChar = 'Україна';
  Parts: array[0..3] of PChar =
    (#$D1#$96, #$D1#$97, #$D2#$91, #$D1#$94);

var
  Same: PChar;

begin
  { Temporary byte report for FPC's actual UTF-8 PChar representation. }
  WriteLn('NAME ', Ord(Name[0]), ' ', Ord(Name[1]), ' ', Ord(Name[2]), ' ',
    Ord(Name[3]), ' ', Ord(Name[4]), ' ', Ord(Name[5]), ' ',
    Ord(Name[6]), ' ', Ord(Name[7]), ' ', Ord(Name[8]), ' ',
    Ord(Name[9]), ' ', Ord(Name[10]), ' ', Ord(Name[11]), ' ',
    Ord(Name[12]), ' ', Ord(Name[13]), ' ', Ord(Name[14]));
  { "Україна": У D0 A3, к D0 BA, р D1 80, а D0 B0, ї D1 97, н D0 BD, а D0 B0. }
  if Ord(Name[0]) <> $D0 then Halt(1);
  if Ord(Name[1]) <> $A3 then Halt(2);
  if Ord(Name[4]) <> $D1 then Halt(3);
  if Ord(Name[5]) <> $80 then Halt(4);
  if Ord(Name[8]) <> $D1 then Halt(5);
  if Ord(Name[9]) <> $97 then Halt(6);
  if Ord(Name[14]) <> 0 then Halt(7);

  { One-letter PChar constants are UTF-8 byte pairs plus the terminator. }
  if Ord(Parts[0][0]) <> $D1 then Halt(8);
  if Ord(Parts[0][1]) <> $96 then Halt(9);
  if Ord(Parts[1][0]) <> $D1 then Halt(10);
  if Ord(Parts[1][1]) <> $97 then Halt(11);
  if Ord(Parts[2][0]) <> $D2 then Halt(12);
  if Ord(Parts[2][1]) <> $91 then Halt(13);
  if Ord(Parts[3][0]) <> $D1 then Halt(14);
  if Ord(Parts[3][1]) <> $94 then Halt(15);
  if Ord(Parts[3][2]) <> 0 then Halt(16);

  Same := 'Україна';
  if Ord(Same[8]) <> $D1 then Halt(17);
  if Ord(Same[9]) <> $97 then Halt(18);
  Halt(0);
end.
