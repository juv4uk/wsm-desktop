{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Differential fixture: ObjFPC initialized global variables. }
program initialized_variables;

{$mode objfpc}{$H-}{$J-}

var
  InitialCount: LongInt = 7;
  InitialMask: LongWord = $FF;
  Ready: Boolean = False;
  Handle: Pointer = nil;

begin
  if InitialCount <> 7 then
    Halt(1);
  if InitialMask <> $FF then
    Halt(2);
  if Ready then
    Halt(3);
  if Handle <> nil then
    Halt(4);

  InitialCount := InitialCount + 1;
  if InitialCount <> 8 then
    Halt(5);
end.
