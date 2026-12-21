{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_public_name;

{$mode fpc}{$CODEPAGE UTF8}{$ASMMODE INTEL}

procedure ExportedRoutine(Value: LongInt); cdecl; public name 'kistochka_public_alias';
begin
  if Value <> 1 then
    Halt(7);
end;

procedure ExportedAsm; assembler; nostackframe; public name 'kistochka_asm_alias';
asm
  mov rax, rax
end;

begin
  ExportedRoutine(1);
end.
