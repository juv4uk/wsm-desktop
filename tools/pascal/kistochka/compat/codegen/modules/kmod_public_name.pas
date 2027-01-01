{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ public name перевіряється на символах модуля, як це визначає FPC. }
unit kmod_public_name;

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}{$ASMMODE INTEL}

interface

procedure ExportedRoutine(Value: LongInt); cdecl;
procedure ExportedAsm; cdecl;

implementation

procedure ExportedRoutine(Value: LongInt); cdecl; public name 'kistochka_public_alias';
begin
  if Value <> 1 then
    Halt(7);
end;

procedure ExportedAsm; cdecl; assembler; nostackframe; public name 'kistochka_asm_alias';
asm
  mov rax, rax
end;

end.
