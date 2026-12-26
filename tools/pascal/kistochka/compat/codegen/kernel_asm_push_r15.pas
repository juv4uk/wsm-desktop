{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ push/pop r15 у вбудованому асемблері. r15 у Кісточці - база глобальних
  змінних (читає її лише генератор), тож писати в нього й далі заборонено,
  але зберегти й відновити його навколо свого коду треба вміти: саме так
  робить kernel/src/wsm.vmx.pas:242 `push r15` / :294 `pop r15` у RunGuest.
  Дзеркало цієї пари. Пара збалансована, тож глобальна база лишається
  цілою, і обидві програми друкують те саме й виходять з тим самим кодом. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_push_r15;

var
  Total: LongInt;

function AddFive(X: LongInt): LongInt; assembler; nostackframe;
asm
  push r15
  push rbx
  mov rbx, rdi
  add rbx, 5
  mov rax, rbx
  pop rbx
  pop r15
end;

procedure SaveRestoreOnly; assembler; nostackframe;
asm
  push r15
  pop r15
end;

begin
  Total := AddFive(37);
  SaveRestoreOnly;
  WriteLn('total=', Total);
  Halt(0);
end.
