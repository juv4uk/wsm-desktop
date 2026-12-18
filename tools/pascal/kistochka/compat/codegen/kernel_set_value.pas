{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Множина як значення: стала множина присвоюється змінній типу set of. }
{$mode objfpc}{$H-}
program kernel_set_value;

type
  TK = (kA, kB, kC, kD, kE);
  TSet = set of TK;

var
  S, T: TSet;
begin
  S := [kA, kC];
  if not (kA in S) then Halt(1);
  if kB in S then Halt(2);
  if not (kC in S) then Halt(3);
  if kD in S then Halt(4);

  S := [];
  if kA in S then Halt(5);

  S := [kB];
  if not (kB in S) then Halt(6);
  if kA in S then Halt(7);

  T := [kA, kC];
  S := T;
  if not (kA in S) then Halt(8);
  if kB in S then Halt(9);

  Halt(41);
end.
