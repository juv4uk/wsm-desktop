{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Керуючі регістри в asm: запис `mov cr0, rdi`, `mov cr4, rdi` (0F 22 /r) і
  читання `mov rax, cr0` (0F 20 /r). Дзеркало kernel/src/wsm.vmx.pas:138
  `mov cr0, rdi` і :143 `mov cr4, rdi` у WriteCr0/WriteCr4.
  Підпрограми з cr* не викликаються: з кільця 3 така інструкція дає #GP, тож
  фікстура звіряє саме кодогенерацію - обидві програми друкують те саме й
  виходять з тим самим кодом. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_control_write;

var
  Ready: LongInt;

function ReadCr0: QWord; assembler; nostackframe;
asm
  mov rax, cr0
end;

procedure WriteCr0(Value: QWord); assembler; nostackframe;
asm
  mov cr0, rdi
end;

procedure WriteCr4(Value: QWord); assembler; nostackframe;
asm
  mov cr4, rdi
end;

procedure WriteCr3(Value: QWord); assembler; nostackframe;
asm
  mov cr3, rdi
end;

function Twice(X: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, edi
  add eax, edi
  ret
end;

begin
  Ready := Twice(21);
  WriteLn('ready=', Ready);
  Halt(0);
end.
