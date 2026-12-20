{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: x86-64 прив~язки для VirtIO над PCI: доступ до MMIO у в╕дображеному в╕кн╕ й fence.

  Прив╕лейованих ╕нструкц╕й тут нема╓ (лише mov ╕ mfence), але читання/запис MMIO можлив╕
  т╕льки п╕сля в╕дображення в╕кна ядром (wsm_mmio_map), тому hosted-тести лише компонують
  цей модуль. Кожен доступ це окрема асемблерна п╕дпрограма, тож комп╕лятор не може злити,
  переставити чи викинути звернення до рег╕стр╕в пристрою.

  Context колбек╕в MmioRead/MmioWrite/EnsureMapped це PMmioWindow.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_virtio_x86_64;

interface

uses wsm_mmio_map;

function WsmVirtioX86MmioRead(Context:Pointer; Physical:QWord; Width:Byte;
  out Value:LongWord):Boolean; cdecl;
function WsmVirtioX86MmioWrite(Context:Pointer; Physical:QWord; Width:Byte;
  Value:LongWord):Boolean; cdecl;
{ Сум╕сна з TPCIIsMapped: в╕добража╓ й п╕дтверджу╓ д╕апазон BAR. }
function WsmVirtioX86EnsureMapped(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
procedure WsmVirtioX86Fence(Context:Pointer);

implementation

{$asmmode att}

function RawRead8(Address:QWord):LongWord; cdecl; assembler; nostackframe;
asm
  movzbl (%rdi), %eax
end;

function RawRead16(Address:QWord):LongWord; cdecl; assembler; nostackframe;
asm
  movzwl (%rdi), %eax
end;

function RawRead32(Address:QWord):LongWord; cdecl; assembler; nostackframe;
asm
  movl (%rdi), %eax
end;

procedure RawWrite8(Address:QWord; Value:LongWord); cdecl; assembler; nostackframe;
asm
  movb %sil, (%rdi)
end;

procedure RawWrite16(Address:QWord; Value:LongWord); cdecl; assembler; nostackframe;
asm
  movw %si, (%rdi)
end;

procedure RawWrite32(Address:QWord; Value:LongWord); cdecl; assembler; nostackframe;
asm
  movl %esi, (%rdi)
end;

procedure RawFence; cdecl; assembler; nostackframe;
asm
  mfence
end;

function Resolve(Context:Pointer; Physical:QWord; Width:Byte;
  out Virt:QWord):Boolean;
begin
  Virt:=0; Result:=False;
  if Context=nil then Exit;
  if not (Width in [1,2,4]) then Exit;
  if (Physical and QWord(Width-1))<>0 then Exit;
  Result:=WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical,Virt);
end;

function WsmVirtioX86MmioRead(Context:Pointer; Physical:QWord; Width:Byte;
  out Value:LongWord):Boolean; cdecl;
var V:QWord;
begin
  Value:=0;
  if not Resolve(Context,Physical,Width,V) then Exit(False);
  case Width of
    1: Value:=RawRead8(V);
    2: Value:=RawRead16(V);
  else Value:=RawRead32(V);
  end;
  Result:=True;
end;

function WsmVirtioX86MmioWrite(Context:Pointer; Physical:QWord; Width:Byte;
  Value:LongWord):Boolean; cdecl;
var V:QWord;
begin
  if not Resolve(Context,Physical,Width,V) then Exit(False);
  case Width of
    1: RawWrite8(V,Value);
    2: RawWrite16(V,Value);
  else RawWrite32(V,Value);
  end;
  Result:=True;
end;

function WsmVirtioX86EnsureMapped(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
var E:TMmioError; V:QWord;
begin
  Result:=False;
  if Context=nil then Exit;
  if not WsmMmioWindowMap(PMmioWindow(Context)^,Physical,Length,E) then Exit;
  { П╕дтверджу╓мо обидва кра╖ д╕апазону, а не лише усп╕х виклику. }
  Result:=WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical,V) and
    WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical+(Length-1),V);
end;

procedure WsmVirtioX86Fence(Context:Pointer);
begin
  RawFence;
end;

end.
