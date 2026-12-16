{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  x86-64 bindings for the read-only CPUID/RDMSR assembly primitives.

  CPUID is unprivileged. RDMSR is CPL0-only and can fault if an MSR is not
  implemented; WsmX86CpuCaptureHardwareCpl0 gates all indices from CPUID and
  MTRRCAP before issuing those reads. Never call it from hosted user mode.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_x86_cpu_x86_64;

interface

uses wsm_x86_cpu;

function WsmX86ReadCpuid(Leaf, SubLeaf: LongWord;
  out Eax, Ebx, Ecx, Edx: LongWord): Boolean; cdecl;

{ CPL0-only: the caller must have verified that MsrIndex is supported. }
function WsmX86ReadMsr64(MsrIndex: LongWord;
  out Value: QWord): Boolean; cdecl;

{ CPL0-only: returns the current CR0 value without modifying it. }
function WsmX86ReadCr0: QWord; cdecl;

function WsmX86CpuBindProbeSource(
  var Source: TX86CpuProbeSource): Boolean;

{ CPL0-only: performs CPUID then capability-gated PAT/MTRR RDMSR reads. }
function WsmX86CpuCaptureHardwareCpl0(
  out Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;

implementation

function WsmX86ReadCpuid(Leaf, SubLeaf: LongWord;
  out Eax, Ebx, Ecx, Edx: LongWord): Boolean; cdecl;
  external name 'wsm_x86_cpuid';

function WsmX86ReadMsr64(MsrIndex: LongWord;
  out Value: QWord): Boolean; cdecl;
  external name 'wsm_x86_rdmsr64';

function WsmX86ReadCr0: QWord; cdecl;
  external name 'wsm_x86_read_cr0';

function ReadCpuidAdapter(Context: Pointer; Leaf, SubLeaf: LongWord;
  out Eax, Ebx, Ecx, Edx: LongWord): Boolean; cdecl;
begin
  Result := WsmX86ReadCpuid(Leaf, SubLeaf, Eax, Ebx, Ecx, Edx);
end;

function ReadMsrAdapter(Context: Pointer; MsrIndex: LongWord;
  out Value: QWord): Boolean; cdecl;
begin
  Result := WsmX86ReadMsr64(MsrIndex, Value);
end;

function WsmX86CpuBindProbeSource(
  var Source: TX86CpuProbeSource): Boolean;
begin
  FillChar(Source, SizeOf(Source), 0);
  Source.Context := nil;
  Source.ReadCpuid := @ReadCpuidAdapter;
  Source.ReadMsr64 := @ReadMsrAdapter;
  Result := True;
end;

function WsmX86CpuCaptureHardwareCpl0(
  out Snapshot: TX86CpuSnapshot;
  out Error: TX86CpuProbeError): Boolean;
var
  Source: TX86CpuProbeSource;
begin
  FillChar(Snapshot, SizeOf(Snapshot), 0);
  Error := xceNone;
  if not WsmX86CpuBindProbeSource(Source) then
  begin
    Error := xceMissingCpuidReader;
    Exit(False);
  end;
  Result := WsmX86CpuCapture(Source, Snapshot, Error);
end;

end.
