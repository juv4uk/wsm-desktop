{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  x86-64 composition boundary for modern VirtIO PCI discovery.

  PCI configuration reads use the serialized mechanism #1 adapter. Every
  Common/Notify/DeviceCfg BAR interval is independently proved mapped through
  the active CR3 direct-map page tables. No device MMIO register is touched.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_virtio_pci_x86_64;

interface

uses wsm_virtio_pci, wsm_dma_x86_64;

type
  TPciX86VirtioContext = record
    PciConfigContext: Pointer;
    MemoryMap: TDmaX86MemoryMap;
  end;
  PPciX86VirtioContext = ^TPciX86VirtioContext;

function WsmVirtioPciX86Discover(Context: Pointer;
  out Transport: TVirtioPciTransport;
  out Error: TVirtioPciError): Boolean;

implementation

uses wsm_pci_mech1, wsm_mmio_x86_64;

function ReadConfig(Context: Pointer; const Bdf: TPCIBdf;
  Offset: Word; out Value: LongWord): Boolean; cdecl;
var
  C: PPciX86VirtioContext;
begin
  Value := 0;
  Result := False;
  if Context = nil then Exit;
  C := PPciX86VirtioContext(Context);
  if C^.PciConfigContext = nil then Exit;
  Result := WsmPciMechanism1Read32(C^.PciConfigContext,
    Bdf, Offset, Value);
end;

function IsMapped(Context: Pointer; Physical,
  ByteLength: QWord): Boolean; cdecl;
var
  C: PPciX86VirtioContext;
begin
  Result := False;
  if Context = nil then Exit;
  C := PPciX86VirtioContext(Context);
  Result := WsmMmioX86IsMapped(@C^.MemoryMap, Physical, ByteLength);
end;

function WsmVirtioPciX86Discover(Context: Pointer;
  out Transport: TVirtioPciTransport;
  out Error: TVirtioPciError): Boolean;
var
  C: PPciX86VirtioContext;
  CheckedMap: TDmaX86MemoryMap;
begin
  FillChar(Transport, SizeOf(Transport), 0);
  Result := False;
  Error := vpeMissingCallback;
  if Context = nil then Exit;
  C := PPciX86VirtioContext(Context);
  if C^.PciConfigContext = nil then Exit;
  if not WsmDmaX86Init(CheckedMap, C^.MemoryMap.PhysicalMemoryOffset,
    C^.MemoryMap.MapContext, C^.MemoryMap.IsReadable) then
  begin Error := vpeRangeNotMapped; Exit; end;
  Result := WsmVirtioPciDiscover(Context, @ReadConfig, @IsMapped,
    Transport, Error);
end;

end.
