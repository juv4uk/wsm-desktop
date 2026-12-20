{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wide_compare;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  A, B: LongInt;
begin
  A := 2000000000;
  { Обидв╕ сторони обчислюються в 64 б╕тах, тому переповнення тут нема. }
  if A + A < 0 then Halt(1);
  { Присво╓ння лиша╓ молодш╕ 32 б╕ти. }
  B := A + A;
  if B > 0 then Halt(2);
  if B <> -294967296 then Halt(3);
  Halt(42)
end.
