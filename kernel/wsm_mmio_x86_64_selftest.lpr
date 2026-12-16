{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Adapter guard tests; no privileged CR3 or MMIO instruction is executed. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_mmio_x86_64_selftest;

uses
  wsm_virtio_pci, wsm_dma_x86_64, wsm_mmio_x86_64,
  wsm_virtio_pci_x86_64;

var
  Context: TPciX86VirtioContext;
  Transport: TVirtioPciTransport;
  Error: TVirtioPciError;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failures); WriteLn('FAIL ', Name); end;
end;

begin
  Checks := 0;
  Failures := 0;
  FillChar(Context, SizeOf(Context), 0);

  Check('rejects a nil MMIO mapping context before CR3 access',
    not WsmMmioX86IsMapped(nil, $F0001000, $100));

  Check('rejects an empty direct-map context before CR3 access',
    not WsmMmioX86IsMapped(@Context.MemoryMap, $F0001000, $100));

  Check('rejects missing composite PCI context before config reads',
    not WsmVirtioPciX86Discover(nil, Transport, Error) and
    (Error = vpeMissingCallback));

  Check('rejects missing PCI mechanism context before config reads',
    not WsmVirtioPciX86Discover(@Context, Transport, Error) and
    (Error = vpeMissingCallback));

  Context.PciConfigContext := @Context;
  Check('rejects absent BootInfo direct-map proof before config scan',
    not WsmVirtioPciX86Discover(@Context, Transport, Error) and
    (Error = vpeRangeNotMapped));

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then Halt(1);
  WriteLn('WSM_MMIO_X86_64_SELFTEST_OK');
end.
