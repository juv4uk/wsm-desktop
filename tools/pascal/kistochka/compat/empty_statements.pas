{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program empty_statements;

{$mode objfpc}{$H-}{$J-}

var
  Flag: Boolean;
  Count: LongInt;
begin
  Flag := False;
  if Flag then else Count := 1;
  if Flag then ;
  while Flag do ;
  if Count <> 1 then Halt(1);
end.
