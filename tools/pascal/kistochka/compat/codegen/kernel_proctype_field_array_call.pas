{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик процедурного поля елемента масиву: Items[I].ReadPort(...).
  На цьому стояв kernel/wsm_disk_list.pas:91 (Entries[Index].Read(...)), а
  від нього - wsm.kernel_nvme.pas. Прямий R.F(...) працював, а основа-індекс
  давала ceUnknownName. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_proctype_field_array_call;

type
  TReader = function(Context: PtrUInt; Port: Word; out Value: Byte): Boolean;
  TIo = record
    ReadPort: TReader;
    Tag: LongInt;
  end;

var
  Items: array[0..1] of TIo;
  Value: Byte;
  I: LongInt;

function ReadMock(Context: PtrUInt; Port: Word; out Value: Byte): Boolean;
begin
  Value := Byte(Port);
  Result := Context = 0;
end;

begin
  Items[0].Tag := 10;
  Items[1].Tag := 20;
  Items[0].ReadPort := @ReadMock;
  Items[1].ReadPort := @ReadMock;
  for I := 0 to 1 do
  begin
    if not Items[I].ReadPort(0, Word(7 + I), Value) then Halt(1);
    if Value <> Byte(7 + I) then Halt(2);
    if Items[I].Tag <> 10 * (I + 1) then Halt(3);
  end;
end.
