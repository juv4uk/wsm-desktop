{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  CPL0 x86-64 SystemIO primitives for wsm.power.
  Hosted tests may link this unit but must never invoke its callbacks.
}
unit wsm.power_x86_64;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm.power;

function WsmPowerX86Bind(var Io: TWsmPowerIo): Boolean;

implementation

{$asmmode att}

function PortRead8(Context: Pointer; Port: Word; out Value: Byte): Boolean;
  cdecl; assembler; nostackframe;
asm
  testq %rdx, %rdx
  jz .Lpower_read8_fail
  movq %rdx, %rcx
  movw %si, %dx
  inb %dx, %al
  movb %al, (%rcx)
  movb $1, %al
  ret
.Lpower_read8_fail:
  xorl %eax, %eax
end;

function PortWrite8(Context: Pointer; Port: Word; Value: Byte): Boolean;
  cdecl; assembler; nostackframe;
asm
  movb %dl, %cl
  movw %si, %dx
  movb %cl, %al
  outb %al, %dx
  movb $1, %al
end;

function PortRead16(Context: Pointer; Port: Word; out Value: Word): Boolean;
  cdecl; assembler; nostackframe;
asm
  testq %rdx, %rdx
  jz .Lpower_read16_fail
  movq %rdx, %rcx
  movw %si, %dx
  inw %dx, %ax
  movw %ax, (%rcx)
  movb $1, %al
  ret
.Lpower_read16_fail:
  xorl %eax, %eax
end;

function PortWrite16(Context: Pointer; Port: Word; Value: Word): Boolean;
  cdecl; assembler; nostackframe;
asm
  movw %dx, %ax
  movw %si, %dx
  outw %ax, %dx
  movb $1, %al
end;

function WsmPowerX86Bind(var Io: TWsmPowerIo): Boolean;
begin
  Io.Context := nil;
  Io.ReadPort8 := @PortRead8;
  Io.WritePort8 := @PortWrite8;
  Io.ReadPort16 := @PortRead16;
  Io.WritePort16 := @PortWrite16;
  Result := True;
end;

end.
