{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ forward: вза╓мна рекурс╕я, виклик до т╕ла, функц╕я й процедура. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_forward;
var
  Trace: LongInt;

function IsOdd(N: LongInt): Boolean; forward;

function IsEven(N: LongInt): Boolean;
begin
  if N = 0 then
    Result := True
  else
    Result := IsOdd(N - 1);
end;

function IsOdd(N: LongInt): Boolean;
begin
  if N = 0 then
    Result := False
  else
    Result := IsEven(N - 1);
end;

procedure Later(var T: LongInt; Add: LongInt); forward;

procedure First;
begin
  Later(Trace, 5);
  Later(Trace, 7);
end;

procedure Later(var T: LongInt; Add: LongInt);
begin
  T := T + Add;
end;

begin
  Trace := 0;
  First;
  if Trace <> 12 then Halt(1);
  if not IsEven(10) then Halt(2);
  if IsEven(7) then Halt(3);
  if not IsOdd(9) then Halt(4);
  Halt(40);
end.
