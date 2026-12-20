{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приналежність до переліку: X in [a, b, lo..hi]. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_inset;
var
  N, Hits: LongInt;
  C: Char;
  B: Byte;
begin
  Hits := 0;
  for N := 0 to 20 do
    if N in [1, 3, 5..7, 15] then
      Inc(Hits);
  if Hits <> 6 then Halt(1);
  C := 'x';
  if not (C in ['a'..'z']) then Halt(2);
  if C in ['0'..'9', 'A'..'Z'] then Halt(3);
  B := 200;
  if not (B in [100..255]) then Halt(4);
  if B in [1, 2] then Halt(5);
  if not (Ord('c') - 97 in [0, 2]) then Halt(6);
  Halt(40);
end.
