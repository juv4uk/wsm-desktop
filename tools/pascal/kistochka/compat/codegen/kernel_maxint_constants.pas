{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Цілі сталі System у режимі fpc: MaxInt (32767 - так у FPC на всіх
  платформах), MaxSmallInt (32767), MaxLongInt (2147483647). Стіна:
  ui/src/vy_faily_view.pas:220 `FailyMove(-MaxInt div 2)` - ім'я MaxInt
  давало ceUnknownName.

  Що перевіряється: значення сталих у виразі, `-MaxInt div 2`, друк через
  Str; усе порівнюється з FPC побайтно. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_maxint_constants;

var
  S: string;

begin
  WriteLn(MaxInt);
  WriteLn(MaxSmallInt);
  WriteLn(MaxLongInt);
  WriteLn(-MaxInt div 2);
  WriteLn(MaxInt + 1);
  Str(MaxLongInt, S);
  WriteLn(S);
  if MaxInt = 32767 then
    WriteLn('ok');
end.
