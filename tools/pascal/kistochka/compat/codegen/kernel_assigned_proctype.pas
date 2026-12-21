{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_assigned_proctype;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TCallback = function(Value: LongInt): LongInt;
  TCallbacks = record
    Invoke: TCallback;
  end;

var
  Callbacks: TCallbacks;
  Hook: TCallback;
  P: Pointer;

function Twice(Value: LongInt): LongInt;
begin
  Twice := Value * 2;
end;

begin
  Callbacks.Invoke := nil;
  if Assigned(Callbacks.Invoke) then Halt(1);
  Callbacks.Invoke := @Twice;
  if not Assigned(Callbacks.Invoke) then Halt(2);

  Hook := nil;
  if Assigned(Hook) then Halt(3);
  Hook := @Twice;
  if not Assigned(Hook) then Halt(4);
  if Hook(6) <> 12 then Halt(5);
  if Assigned(nil) then Halt(8);

  P := nil;
  if Assigned(P) then Halt(6);
  P := @Callbacks;
  if not Assigned(P) then Halt(7);
end.