{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: xHCI capability inventory. Режим лише читання:
  PCI discovery і CAP space; без reset, Run/Stop, doorbell, DMA чи USB-команд.
}
{$mode fpc}{$H-}{$J-}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_xhci;

interface

const
  WSM_XHCI_CAP_BYTES = $1C;
  WSM_XHCI_CAP_MAP_BYTES = $1000;

type
  TXhciError = (
    xeNone,
    xeBadArgument,
    xeMmio,
    xeNotController,
    xeBadCapabilityLength,
    xeBadVersion,
    xeNoResources,
    xeBadDoorbellOffset,
    xeBadRuntimeOffset
  );

  TXhciMmioRead = function(Context: Pointer; Physical: QWord; Width: Byte;
    var Value: LongWord): Boolean; cdecl;
  TXhciFence = procedure(Context: Pointer);

  { Навмисно немає MmioWrite: цей модуль фізично не може записувати в xHCI. }
  TXhciEnv = record
    Context: Pointer;
    MmioRead: TXhciMmioRead;
    Fence: TXhciFence;
  end;

  TXhciController = record
    Env: TXhciEnv;
    Base: QWord;
    MapBytes: QWord;
    CapLength: Byte;
    Version: Word;
    HcsParams1: LongWord;
    HcsParams2: LongWord;
    HcsParams3: LongWord;
    HccParams1: LongWord;
    Dboff: LongWord;
    Rtsoff: LongWord;
    MaxSlots: LongWord;
    MaxInterrupters: LongWord;
    MaxPorts: LongWord;
    Address64: Boolean;
    ContextSize64: Boolean;
    Inventoried: Boolean;
  end;

{ Читає лише capability registers за BAR0. MapBytes - вже відображена область MMIO. }
function WsmXhciInventory(var C: TXhciController; const Env: TXhciEnv;
  Base, MapBytes: QWord; var Error: TXhciError): Boolean;

implementation

function ReadReg(const C: TXhciController; Offset: LongWord;
  var Value: LongWord): Boolean;
begin
  Value := 0;
  if not Assigned(C.Env.MmioRead) then
    begin ReadReg := False; Exit; end;
  if (QWord(Offset) + 4 > C.MapBytes) or
     (C.Base > High(QWord) - QWord(Offset)) then
    begin ReadReg := False; Exit; end;
  ReadReg := C.Env.MmioRead(C.Env.Context, C.Base + QWord(Offset), 4, Value);
end;

function WsmXhciInventory(var C: TXhciController; const Env: TXhciEnv;
  Base, MapBytes: QWord; var Error: TXhciError): Boolean;
var
  Cap: LongWord;
begin
  WsmXhciInventory := False;
  Error := xeNone;
  FillChar(C, SizeOf(C), 0);
  C.Env := Env;
  C.Base := Base;
  C.MapBytes := MapBytes;

  if (Base = 0) or ((Base and 3) <> 0) or
     (MapBytes < WSM_XHCI_CAP_BYTES) or
     (MapBytes > High(QWord) - Base) or
     (not Assigned(Env.MmioRead)) then
  begin
    Error := xeBadArgument;
    Exit;
  end;

  if Assigned(Env.Fence) then
    Env.Fence(Env.Context);

  if not ReadReg(C, $00, Cap) then
  begin
    Error := xeMmio;
    Exit;
  end;
  if (Cap = 0) or (Cap = $FFFFFFFF) then
  begin
    Error := xeNotController;
    Exit;
  end;

  C.CapLength := Byte(Cap and $FF);
  C.Version := Word((Cap shr 16) and $FFFF);
  if (C.CapLength < $20) or ((C.CapLength and 3) <> 0) then
  begin
    Error := xeBadCapabilityLength;
    Exit;
  end;
  if C.Version = 0 then
  begin
    Error := xeBadVersion;
    Exit;
  end;

  if not ReadReg(C, $04, C.HcsParams1) or
     not ReadReg(C, $08, C.HcsParams2) or
     not ReadReg(C, $0C, C.HcsParams3) or
     not ReadReg(C, $10, C.HccParams1) or
     not ReadReg(C, $14, C.Dboff) or
     not ReadReg(C, $18, C.Rtsoff) then
  begin
    Error := xeMmio;
    Exit;
  end;

  C.MaxSlots := C.HcsParams1 and $FF;
  C.MaxInterrupters := (C.HcsParams1 shr 8) and $7FF;
  C.MaxPorts := (C.HcsParams1 shr 24) and $FF;
  C.Address64 := (C.HccParams1 and 1) <> 0;
  C.ContextSize64 := (C.HccParams1 and 4) <> 0;

  if (C.MaxSlots = 0) or (C.MaxInterrupters = 0) or (C.MaxPorts = 0) then
  begin
    Error := xeNoResources;
    Exit;
  end;
  if (C.Dboff = 0) or ((C.Dboff and 3) <> 0) then
  begin
    Error := xeBadDoorbellOffset;
    Exit;
  end;
  if (C.Rtsoff = 0) or ((C.Rtsoff and $1F) <> 0) then
  begin
    Error := xeBadRuntimeOffset;
    Exit;
  end;

  C.Inventoried := True;
  Error := xeNone;
  WsmXhciInventory := True;
end;

end.
