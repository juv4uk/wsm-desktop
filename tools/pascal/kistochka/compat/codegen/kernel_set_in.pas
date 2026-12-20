{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Належн╕сть до множини-значення: X in S, де S - зм╕нна типу set of T,
  а не л╕терал. Плюс д╕апазон lo..hi у конструктор╕ множини.
  Кожен крок зв╕ря╓ться з FPC тим самим кодом виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_set_in;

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

  T := [kB, kD];
  S := T;
  if not (kB in S) then Halt(6);
  if not (kD in S) then Halt(7);
  if kA in S then Halt(8);

  S := [kA..kC];
  if not (kA in S) then Halt(9);
  if not (kC in S) then Halt(10);
  if kD in S then Halt(11);

  S := [kA, kC, kE];
  Hits := 0;
  for E := kA to kE do
    if E in S then Inc(Hits);
  if Hits <> 3 then Halt(12);

  Halt(42);
end.
