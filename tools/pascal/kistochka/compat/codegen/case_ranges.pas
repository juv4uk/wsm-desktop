{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program case_ranges;
var
  I, Sum: LongInt; C: Char; B: Byte;
function Kind(N: LongInt): LongInt;
begin
  case N of
    0: Kind := 1;
    1, 2, 3: Kind := 2;
    10..20: Kind := 3;
    -5..-1: Kind := 4;
  else
    Kind := 5;
  end;
end;
begin
  Sum := 0;
  for I := -6 to 22 do
    Sum := Sum + Kind(I);
  C := 'k';
  case C of
    'a'..'j': Sum := Sum + 1;
    'k': Sum := Sum + 100;
  end;
  B := 7;
  case B of
    1: Sum := Sum + 1;
  end;
  case True of
    True: Sum := Sum + 0;
  end;
  Halt(Sum mod 256);
end.
