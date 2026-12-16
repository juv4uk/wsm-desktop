{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Safe PCI command-register preparation for K5 VirtIO MMIO access.

  This stage enables Memory Space decoding and explicitly leaves Bus Master
  Enable clear. DMA may not begin here; a later stage must enable bus mastering
  only after the queue and its proof-backed DMA arena are ready.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_pci_command;

interface

uses wsm_virtio_pci,wsm_pci_mech1;

const
  WSM_PCI_COMMAND_MEMORY_SPACE_ENABLE=Word($0002);
  WSM_PCI_COMMAND_BUS_MASTER_ENABLE=Word($0004);

{ Enables PCI memory decoding, keeps bus mastering disabled, and verifies
  the command register readback. PCI Status[31:16] is not rewritten. }
function WsmPciCommandPrepareMmio(Context:Pointer; const Bdf:TPCIBdf;
  out ObservedCommand:Word;
  out Error:TPciMechanism1Error):Boolean;

implementation

function WsmPciCommandPrepareMmio(Context:Pointer; const Bdf:TPCIBdf;
  out ObservedCommand:Word;
  out Error:TPciMechanism1Error):Boolean;
begin
  Result:=WsmPciMechanism1UpdateCommandEx(Context,Bdf,
    WSM_PCI_COMMAND_MEMORY_SPACE_ENABLE,
    WSM_PCI_COMMAND_BUS_MASTER_ENABLE,ObservedCommand,Error);
  if not Result then Exit;
  Result:=((ObservedCommand and WSM_PCI_COMMAND_MEMORY_SPACE_ENABLE)<>0) and
    ((ObservedCommand and WSM_PCI_COMMAND_BUS_MASTER_ENABLE)=0);
  if not Result then Error:=pmeCommandReadbackMismatch;
end;

end.
