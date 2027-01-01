{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис у r15 у суцільному asm-тілі й справжня rip-відносна адресація
  глобальних. r15 у Кісточці - база глобальних змінних, але в
  `assembler; nostackframe` генератор довкола тіла нічого не пише, крім
  ret, тож asm може взяти r15 під себе й повернути назад, як FPC і робить
  у kernel/src/wsm.vmx.pas: RunGuest (`push r15` :242, `mov r15, qword ptr
  [rax + 120]` :262, `pop r15` :294) і GuestCode (`mov r15, $5A00000F`
  :332). Поки r15 зайнятий чужим значенням, звернення до глобальної
  змінної через [rip + Змінна] мусить бути справжньою rip-відносною
  адресою (.bss за кінцем образу на Linux), а не [r15 + зсув] - інакше
  програма падає або пише в нікуди. Обидві програми друкують те саме й
  виходять з тим самим кодом. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_r15_write;

var
  Slots: array[0..15] of QWord;
  Mark: QWord;
  Counter: QWord;

{ Дзеркало RunGuest: гість бере регістр з GuestRegs[15]. }
function Slot15(P: PQWord): QWord; assembler; nostackframe;
asm
  push r15
  mov r15, qword ptr [rdi + 120]
  mov rax, r15
  pop r15
end;

{ Дзеркало GuestCode: позначка в r15, далі - глобальні через [rip + ...]. }
procedure MarkAndBump; assembler; nostackframe;
asm
  push r15
  mov r15, $5A00000F
  mov qword ptr [rip + Mark], r15
  inc qword ptr [rip + Counter]
  lea rax, [rip + Counter]
  add qword ptr [rax], 10
  pop r15
end;

begin
  Slots[15] := 1234567;
  Mark := 0;
  Counter := 0;
  WriteLn('slot15=', Slot15(@Slots[0]));
  MarkAndBump;
  MarkAndBump;
  WriteLn('mark=', Mark, ' counter=', Counter);
  Halt(0);
end.
