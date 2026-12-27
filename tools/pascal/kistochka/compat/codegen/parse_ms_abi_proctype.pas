{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Процедурний тип із конвенцією Microsoft x64 (`ms_abi_default`): парсер
  Кісточки мусить його розібрати, а кодогенератор - відмовити (ABI ще не
  реалізовано), щоб виклик не пішов конвенцією Кісточки.

  Стіна: kernel/src/wsm.efivars.pas:30 - `TGetVariable = function(...):
  PtrUInt; ms_abi_default;` (UEFI RuntimeServices). До цього розбір падав
  на цьому рядку («неочікуваний елемент»).

  FPC 3.2.2 на Linux приймає цю директиву й програма виконується. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program parse_ms_abi_proctype;

type
  TGetVariable = function(Name, Guid, Attributes: Pointer; var Size: PtrUInt;
    Data: Pointer): PtrUInt; ms_abi_default;

var
  P: TGetVariable;
begin
  P := nil;
  if P = nil then
    WriteLn('nil');
end.
