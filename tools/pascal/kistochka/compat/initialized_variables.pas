{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Global initializers run once; local initializers run on every routine entry. }
program initialized_variables;

{$mode objfpc}{$H-}{$J-}

var
  GlobalCount: LongInt = 5;

procedure VerifyLocalReset;
var
  LocalCount: LongInt = 7;
begin
  if LocalCount <> 7 then
    Halt(1);
  LocalCount := LocalCount + 1;
end;

begin
  if GlobalCount <> 5 then
    Halt(2);
  VerifyLocalReset;
  VerifyLocalReset;
  if GlobalCount <> 5 then
    Halt(3);
end.
