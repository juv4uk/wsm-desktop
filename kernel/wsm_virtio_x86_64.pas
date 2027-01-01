{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: x86-64 прив~язки для VirtIO над PCI: доступ до MMIO у відображеному вікні й fence.

  Привілейованих інструкцій тут немає (лише mov і mfence), але читання/запис MMIO можливі
  тільки після відображення вікна ядром (wsm_mmio_map), тому hosted-тести лише компонують
  цей модуль. Кожен доступ це окрема асемблерна підпрограма, тож компілятор не може злити,
  переставити чи викинути звернення до регістрів пристрою.

  Context колбеків MmioRead/MmioWrite/EnsureMapped це PMmioWindow.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_virtio_x86_64;

interface

uses wsm_mmio_map;

function WsmVirtioX86MmioRead(Context:Pointer; Physical:QWord; Width:Byte;
  var Value:LongWord):Boolean; cdecl;
function WsmVirtioX86MmioWrite(Context:Pointer; Physical:QWord; Width:Byte;
  Value:LongWord):Boolean; cdecl;
{ Сумісна з TPCIIsMapped: відображає й підтверджує діапазон BAR. }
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
  var Virt:QWord):Boolean;
begin
  Virt:=0; Resolve:=False;
  if Context=nil then Exit;
  if not (Width in [1,2,4]) then Exit;
  if (Physical and QWord(Width-1))<>0 then Exit;
  Resolve:=WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical,Virt);
end;

function WsmVirtioX86MmioRead(Context:Pointer; Physical:QWord; Width:Byte;
  var Value:LongWord):Boolean; cdecl;
var V:QWord;
begin
  Value:=0;
  if not Resolve(Context,Physical,Width,V) then begin WsmVirtioX86MmioRead := False; Exit; end;
  case Width of
    1: Value:=RawRead8(V);
    2: Value:=RawRead16(V);
  else Value:=RawRead32(V);
  end;
  WsmVirtioX86MmioRead:=True;
end;

function WsmVirtioX86MmioWrite(Context:Pointer; Physical:QWord; Width:Byte;
  Value:LongWord):Boolean; cdecl;
var V:QWord;
begin
  if not Resolve(Context,Physical,Width,V) then begin WsmVirtioX86MmioWrite := False; Exit; end;
  case Width of
    1: RawWrite8(V,Value);
    2: RawWrite16(V,Value);
  else RawWrite32(V,Value);
  end;
  WsmVirtioX86MmioWrite:=True;
end;

function WsmVirtioX86EnsureMapped(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
var E:TMmioError; V:QWord;
begin
  WsmVirtioX86EnsureMapped:=False;
  if Context=nil then Exit;
  if not WsmMmioWindowMap(PMmioWindow(Context)^,Physical,Length,E) then Exit;
  { Підтверджуємо обидва краї діапазону, а не лише успіх виклику. }
  WsmVirtioX86EnsureMapped:=WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical,V) and
    WsmMmioWindowVirtual(PMmioWindow(Context)^,Physical+(Length-1),V);
end;

procedure WsmVirtioX86Fence(Context:Pointer);
begin
  RawFence;
end;

end.
