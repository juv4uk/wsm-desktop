{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Множина як значення: присвоєння літерала [a, b, lo..hi], порожня
  множина, копія множини і належність до змінної-множини (X in S).
  Межа, яку ця фікстура знімає, описана в #2232: раніше frontend
  приймав лише X in [..], а присвоєння множини відмовляло в codegen. }
{$mode objfpc}{$H-}
program kernel_set_value;

type
  TK = (kA, kB, kC, kD, kE);
  TSet = set of TK;

var
  S, T: TSet;
  E: TK;
  Hits: LongInt;

begin
  S := [kA, kC];
  if not (kA in S) then Halt(1);
  if kB in S then Halt(2);
  if not (kC in S) then Halt(3);
  if kE in S then Halt(4);

  S := [];
  if kA in S then Halt(5);
  if kC in S then Halt(6);

  T := [kB, kD];
  if not (kD in T) then Halt(7);
  if not (kB in T) then Halt(8);

  S := T;
  if not (kB in S) then Halt(9);
  if kA in S then Halt(10);
  if kC in S then Halt(11);

  S := [kA..kC];
  if not (kA in S) then Halt(12);
  if not (kC in S) then Halt(13);
  if kD in S then Halt(14);

  S := [kA, kC, kE];
  Hits := 0;
  for E := kA to kE do
    if E in S then Inc(Hits);
  if Hits <> 3 then Halt(15);

  Halt(41);
end.
