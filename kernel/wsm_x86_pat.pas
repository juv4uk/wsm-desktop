{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Pure x86 PAT decoder and leaf memory-type selector.

  Architectural basis: Intel SDM, Vol. 3A, §13.12:
  IA32_PAT MSR 0x277, legal PAT encodings, and the PAT/PCD/PWT index.
  Intel SDM §13.5.2.2 memory-type combination rules: a PAT UC selection
  yields effective UC for every valid MTRR memory type.

  This unit does not execute CPUID/RDMSR, modify PAT, modify page tables,
  flush caches/TLBs, or attest the absence of aliases. Hardware ownership
  and alias safety remain separate platform responsibilities.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_x86_pat;

interface

uses wsm_dma;

const
  WSM_X86_IA32_PAT_MSR = $277;
  WSM_X86_CPUID_MTRR_EDX_BIT = 12;
  WSM_X86_CPUID_PAT_EDX_BIT = 16;
  WSM_X86_PAT_ENTRY_COUNT = 8;
  WSM_X86_PAT_ENTRY_SHIFT = 8;
  WSM_X86_PAT_TYPE_MASK = $07;
  WSM_X86_PAT_RESERVED_MASK = $F8;
  WSM_X86_PTE_PWT = QWord($08);
  WSM_X86_PTE_PCD = QWord($10);
  WSM_X86_PTE_PAT_4K = QWord($80);
  WSM_X86_PTE_PAT_LARGE = QWord($1000);

type
  TX86MemoryType = (
    xmtUC,
    xmtWC,
    xmtWT,
    xmtWP,
    xmtWB,
    xmtUCMinus
  );

  TX86MtrrMemoryType = (
    xmtMtrrUC,
    xmtMtrrWC,
    xmtMtrrWT,
    xmtMtrrWP,
    xmtMtrrWB
  );

  TX86PatError = (
    xpeNone,
    xpeUnsupported,
    xpeReservedPatBits,
    xpeReservedMemoryType,
    xpeInvalidPageSize,
    xpeInvalidMemoryType,
    xpeMtrrUnsupported
  );

  TX86PatTable = record
  private
    FEntries: array[0..WSM_X86_PAT_ENTRY_COUNT - 1] of TX86MemoryType;
    FValid: Boolean;
  public
    function Entry(Index: LongWord): TX86MemoryType;
    property Valid: Boolean read FValid;
  end;

function WsmX86MtrrSupported(CpuidLeaf1Edx: LongWord): Boolean;
function WsmX86PatSupported(CpuidLeaf1Edx: LongWord): Boolean;

function WsmX86PatDecode(CpuidLeaf1Edx: LongWord;
  Ia32PatValue: QWord; out Table: TX86PatTable;
  out Error: TX86PatError): Boolean;

function WsmX86PatIndexFromLeaf(const Mapping: TDmaPageMapping;
  out PatIndex: Byte; out Error: TX86PatError): Boolean;

function WsmX86PatLeafType(const Table: TX86PatTable;
  const Mapping: TDmaPageMapping; out MemoryType: TX86MemoryType;
  out PatIndex: Byte; out Error: TX86PatError): Boolean;

function WsmX86PatLeafSelectsUC(const Table: TX86PatTable;
  const Mapping: TDmaPageMapping; out PatIndex: Byte;
  out Error: TX86PatError): Boolean;

{ Intel SDM Table 13-7 assumes CR0.CD=0 and CR0.NW=0. }
function WsmX86CombineMemoryTypes(MtrrType: TX86MtrrMemoryType;
  PatType: TX86MemoryType; out EffectiveType: TX86MemoryType): Boolean;

function WsmX86EffectiveMemoryTypeIsUC(PatType: TX86MemoryType;
  MtrrSupported, MtrrEnabled: Boolean; MtrrType: TX86MtrrMemoryType;
  out IsUC: Boolean; out Error: TX86PatError): Boolean;

implementation

function TX86PatTable.Entry(Index: LongWord): TX86MemoryType;
begin
  Result := FEntries[Index and (WSM_X86_PAT_ENTRY_COUNT - 1)];
end;

function WsmX86MtrrSupported(CpuidLeaf1Edx: LongWord): Boolean;
begin
  Result := (CpuidLeaf1Edx and (LongWord(1) shl
    WSM_X86_CPUID_MTRR_EDX_BIT)) <> 0;
end;

function WsmX86PatSupported(CpuidLeaf1Edx: LongWord): Boolean;
begin
  Result := (CpuidLeaf1Edx and (LongWord(1) shl
    WSM_X86_CPUID_PAT_EDX_BIT)) <> 0;
end;

function DecodePatType(Value: Byte; out MemoryType: TX86MemoryType;
  out Error: TX86PatError): Boolean;
begin
  Result := True;
  Error := xpeNone;
  case Value of
    0: MemoryType := xmtUC;
    1: MemoryType := xmtWC;
    4: MemoryType := xmtWT;
    5: MemoryType := xmtWP;
    6: MemoryType := xmtWB;
    7: MemoryType := xmtUCMinus;
  else
    MemoryType := xmtUC;
    Error := xpeReservedMemoryType;
    Result := False;
  end;
end;

function WsmX86PatDecode(CpuidLeaf1Edx: LongWord;
  Ia32PatValue: QWord; out Table: TX86PatTable;
  out Error: TX86PatError): Boolean;
var
  I: LongWord;
  RawEntry: Byte;
  Decoded: TX86MemoryType;
begin
  FillChar(Table, SizeOf(Table), 0);
  Error := xpeNone;
  Result := False;
  if not WsmX86PatSupported(CpuidLeaf1Edx) then
  begin Error := xpeUnsupported; Exit; end;

  for I := 0 to WSM_X86_PAT_ENTRY_COUNT - 1 do
  begin
    RawEntry := Byte((Ia32PatValue shr (I * WSM_X86_PAT_ENTRY_SHIFT)) and
      QWord($FF));
    if (RawEntry and WSM_X86_PAT_RESERVED_MASK) <> 0 then
    begin Error := xpeReservedPatBits; Exit; end;
    if not DecodePatType(RawEntry and WSM_X86_PAT_TYPE_MASK,
      Decoded, Error) then Exit;
    Table.FEntries[I] := Decoded;
  end;

  Table.FValid := True;
  Result := True;
end;

function WsmX86PatIndexFromLeaf(const Mapping: TDmaPageMapping;
  out PatIndex: Byte; out Error: TX86PatError): Boolean;
var
  PatBit: QWord;
  Index: Byte;
begin
  PatIndex := 0;
  Error := xpeNone;
  Result := False;
  if not Mapping.Valid then
  begin Error := xpeInvalidPageSize; Exit; end;

  case Mapping.PageSize of
    dps4K: PatBit := WSM_X86_PTE_PAT_4K;
    dps2M,dps1G: PatBit := WSM_X86_PTE_PAT_LARGE;
  else
    Error := xpeInvalidPageSize;
    Exit;
  end;

  Index := 0;
  if (Mapping.LeafEntry and WSM_X86_PTE_PWT) <> 0 then
    Index := Index or 1;
  if (Mapping.LeafEntry and WSM_X86_PTE_PCD) <> 0 then
    Index := Index or 2;
  if (Mapping.LeafEntry and PatBit) <> 0 then
    Index := Index or 4;

  PatIndex := Index;
  Result := True;
end;

function WsmX86PatLeafType(const Table: TX86PatTable;
  const Mapping: TDmaPageMapping; out MemoryType: TX86MemoryType;
  out PatIndex: Byte; out Error: TX86PatError): Boolean;
begin
  MemoryType := xmtUC;
  PatIndex := 0;
  Error := xpeNone;
  Result := False;
  if not Table.Valid then
  begin Error := xpeUnsupported; Exit; end;
  if not WsmX86PatIndexFromLeaf(Mapping,PatIndex,Error) then Exit;
  MemoryType := Table.Entry(PatIndex);
  Result := True;
end;

function WsmX86PatLeafSelectsUC(const Table: TX86PatTable;
  const Mapping: TDmaPageMapping; out PatIndex: Byte;
  out Error: TX86PatError): Boolean;
var MemoryType: TX86MemoryType;
begin
  Result := WsmX86PatLeafType(Table,Mapping,MemoryType,PatIndex,Error);
  if not Result then Exit;
  Result := MemoryType = xmtUC;
end;

function WsmX86CombineMemoryTypes(MtrrType: TX86MtrrMemoryType;
  PatType: TX86MemoryType; out EffectiveType: TX86MemoryType): Boolean;
begin
  EffectiveType := xmtUC;
  Result := True;
  { Intel SDM Vol. 3A Table 13-7, normal cache mode (CR0.CD=0, NW=0). }
  case MtrrType of
    xmtMtrrUC:
      case PatType of
        xmtUC,xmtUCMinus,xmtWT,xmtWB,xmtWP:
          EffectiveType := xmtUC;
        xmtWC: EffectiveType := xmtWC;
      else Result := False;
      end;
    xmtMtrrWC:
      case PatType of
        xmtUC,xmtWT,xmtWP: EffectiveType := xmtUC;
        xmtUCMinus,xmtWC,xmtWB: EffectiveType := xmtWC;
      else Result := False;
      end;
    xmtMtrrWT:
      case PatType of
        xmtUC,xmtUCMinus: EffectiveType := xmtUC;
        xmtWC: EffectiveType := xmtWC;
        xmtWT,xmtWB: EffectiveType := xmtWT;
        xmtWP: EffectiveType := xmtWP;
      else Result := False;
      end;
    xmtMtrrWB:
      case PatType of
        xmtUC,xmtUCMinus: EffectiveType := xmtUC;
        xmtWC: EffectiveType := xmtWC;
        xmtWT: EffectiveType := xmtWT;
        xmtWB: EffectiveType := xmtWB;
        xmtWP: EffectiveType := xmtWP;
      else Result := False;
      end;
    xmtMtrrWP:
      case PatType of
        xmtUC: EffectiveType := xmtUC;
        xmtUCMinus,xmtWC: EffectiveType := xmtWC;
        xmtWT: EffectiveType := xmtWT;
        xmtWB,xmtWP: EffectiveType := xmtWP;
      else Result := False;
      end;
  else
    Result := False;
  end;
end;

function WsmX86EffectiveMemoryTypeIsUC(PatType: TX86MemoryType;
  MtrrSupported, MtrrEnabled: Boolean; MtrrType: TX86MtrrMemoryType;
  out IsUC: Boolean; out Error: TX86PatError): Boolean;
var EffectiveType: TX86MemoryType;
begin
  IsUC := False;
  Error := xpeNone;
  Result := False;

  if not MtrrSupported then
  begin Error := xpeMtrrUnsupported; Exit; end;
  if not MtrrEnabled then MtrrType := xmtMtrrUC;
  if not WsmX86CombineMemoryTypes(MtrrType,PatType,EffectiveType) then
  begin Error := xpeInvalidMemoryType; Exit; end;
  IsUC := EffectiveType = xmtUC;
  Result := True;
end;

end.
