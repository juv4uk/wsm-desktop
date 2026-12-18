{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
unit kmod_counter;

interface

const
  Step = 3;

var
  Total: LongInt;

procedure Bump(N: LongInt);
function Twice(N: LongInt): LongInt;
function Calls: LongInt;

implementation

var
  Used: LongInt;

function Twice(N: LongInt): LongInt;
begin
  Twice := N * 2;
end;

procedure Bump(N: LongInt);
begin
  Used := Used + 1;
  Total := Total + Twice(N) + Step;
end;

function Calls: LongInt;
begin
  Calls := Used;
end;

end.
