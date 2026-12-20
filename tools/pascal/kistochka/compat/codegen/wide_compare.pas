{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wide_compare;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  A, B: LongInt;
begin
  A := 2000000000;
  { Обидві сторони обчислюються в 64 бітах, тому переповнення тут нема. }
  if A + A < 0 then Halt(1);
  { Присвоєння лишає молодші 32 біти. }
  B := A + A;
  if B > 0 then Halt(2);
  if B <> -294967296 then Halt(3);
  Halt(42)
end.
