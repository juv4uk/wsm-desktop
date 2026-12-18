{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Множина як значення: стала множина [a, b] присвоюється змінній set of T. }
{$mode objfpc}{$H-}
program kernel_set_value;

type
  TK = (kA, kB, kC, kD, kE);
  TSet = set of TK;

var
  S, T: TSet;
begin
  S := [kA, kC];
  S := [];
  S := [kB];
  T := [kA, kC, kD];
  S := T;
  Halt(41);
end.
