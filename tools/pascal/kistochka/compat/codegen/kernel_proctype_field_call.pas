{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_proctype_field_call;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TReader = function(Context: Pointer; Port: Word; out Value: Byte): Boolean; cdecl;
  TIo = record
    ReadPort: TReader;
  end;

var
  Io: TIo;
  Value: Byte;

function ReadMock(Context: Pointer; Port: Word; out Value: Byte): Boolean; cdecl;
begin
  Value := Byte(Port);
  Result := Context = nil;
end;

begin
  Io.ReadPort := @ReadMock;
  if not Io.ReadPort(nil, 7, Value) then Halt(1);
  if Value <> 7 then Halt(2);
end.