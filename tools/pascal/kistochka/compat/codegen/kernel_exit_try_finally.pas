{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Exit усередині try..finally виконує блоки "нарешті" зсередини назовні,
  як FPC: спершу найглибший, потім зовнішній, і лише тоді повертається.
  wsm_pci_mech1.pas виходить так із try-тіла після невдалого запису. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_exit_try_finally;

var
  Trace: LongInt;

procedure Step(N: LongInt);
begin
  Trace := Trace * 10 + N;
end;

procedure Inner(Stop: Boolean);
begin
  try
    Step(1);
    if Stop then Exit;
    Step(2);
  finally
    Step(3);
  end;
  Step(4);
end;

procedure Outer(Stop: Boolean);
begin
  try
    Step(5);
    Inner(Stop);
    Step(6);
  finally
    Step(7);
  end;
end;

function ValueInTry(X: LongInt): LongInt;
begin
  Result := 1;
  try
    if X = 0 then Exit(10);
    Result := 2;
  finally
    Result := Result + 100;
    WriteLn('finally');
  end;
  Result := 3;
end;

var
  V: LongInt;

begin
  Trace := 0;
  Outer(True);
  WriteLn('trace=', Trace);
  Trace := 0;
  Outer(False);
  WriteLn('trace=', Trace);
  V := ValueInTry(0);
  WriteLn('value=', V);
  V := ValueInTry(1);
  WriteLn('value=', V);
  Trace := 0;
  try
    Step(8);
    if Trace > 0 then
      Exit;
    Step(9);
  finally
    Step(9);
    WriteLn('main=', Trace);
  end;
  WriteLn('unreachable');
end.
