{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Множина як значення: стала множина присвоюється змінній типу set of.
  Перевіряється саме присвоєння: [a, b] праворуч від := розбирається
  парсером виразів і згортається кодогенератором у бітову маску.
  Приналежність до множини-змінної (kA in S) — окрема стіна. }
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
