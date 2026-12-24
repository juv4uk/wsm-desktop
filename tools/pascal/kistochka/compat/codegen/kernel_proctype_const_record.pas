{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `const`-запис у процедурному типі: підпис колбека передає запис адресою,
  як і `var`, а не копією.

  Це та сама форма, що в `kernel/wsm_virtio_pci.pas`:
  `TPCIPortRead32 = function(Context: Pointer; const Bdf: TPCIAddr;
  Offset: Word; out Value: LongWord): Boolean; cdecl;`. Кісточка раніше
  відмовляла на `const`-записі в процедурному типі (ceUnsupported), хоч у
  власній рутині те саме вже приймалося. Якщо б підпис казав "за значенням",
  тіло прочитало б перші 8 байтів запису як адресу - число нижче змінилося б
  або програма впала б, тож збіг із FPC і є доказом, що передається адреса. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$modeswitch out}
program kernel_proctype_const_record;

type
  TKernelAddress = record
    Bus, Device, Sub: Byte;
    Reserved: LongWord;
  end;

  { Колбек ядра: адресу пристрою читає, значення пише назад. }
  TKernelReader = function(Context: Pointer; const Address: TKernelAddress;
    out Value: LongWord): Boolean; cdecl;

var
  Slot: TKernelAddress;
  Value: LongWord;
  Reader: TKernelReader;

function Probe(Context: Pointer; const Address: TKernelAddress;
  out Value: LongWord): Boolean; cdecl;
begin
  Value := Address.Bus * 100 + Address.Device * 10 + Address.Sub;
  Probe := Context = nil;
end;

begin
  Slot.Bus := 3;
  Slot.Device := 7;
  Slot.Sub := 5;
  Slot.Reserved := 0;
  Value := 0;
  Reader := @Probe;
  if Reader(nil, Slot, Value) then
    WriteLn('proctype_const_record value=', Value)
  else
    WriteLn('proctype_const_record context_set');
end.
