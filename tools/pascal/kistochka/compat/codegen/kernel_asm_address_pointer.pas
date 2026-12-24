{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ @ asm-рутини без cdecl: адреса входу як Pointer.

  У ядрі цю адресу кладуть у таблицю обробників переривань
  (`InstallGate(0, @WsmException0, Selector)` у wsm.kernel_irq) і в
  callback-поле, яке ніколи не викликають через покажчик. Тому @ такої
  рутини - це звичайний Pointer, а не значення процедурного типу:
  у процедурну змінну вона, як і раніше, не йде (refuse_proctype_asm).
  Код виходу 20 - адреса та сама, що в @Trap. }
{$mode fpc}{$H-}{$J-}{$asmmode intel}
program kernel_asm_address_pointer;

var
  Handler, Again: Pointer;
  Same: Boolean;

procedure Trap; assembler; nostackframe;
asm
  mov eax, 7
  ret
end;

procedure Install(P: Pointer);
begin
  Handler := P;
end;

begin
  Install(@Trap);
  Again := Pointer(@Trap);
  Same := Handler = Again;
  if Same then
    Halt(20)
  else
    Halt(21);
end.
