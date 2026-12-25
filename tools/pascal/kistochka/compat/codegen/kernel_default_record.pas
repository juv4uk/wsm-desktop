{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_default_record;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TInner = record
    ByteValue: Byte;
  end;

  TState = record
    Address: QWord;
    Enabled: Boolean;
    Inner: TInner;
  end;

var
  State: TState;

begin
  State.Address := High(QWord);
  State.Enabled := True;
  State.Inner.ByteValue := 42;
  State := Default(TState);
  if State.Address <> 0 then Halt(1);
  if State.Enabled then Halt(2);
  if State.Inner.ByteValue <> 0 then Halt(3);
end.