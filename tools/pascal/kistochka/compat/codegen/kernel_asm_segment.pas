{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сегментні регістри в inline asm: `mov r16, sreg` і `mov sreg, r16`.

  kernel/src/wsm.kernel_irq.pas має `mov ax, cs` у CurrentCodeSelector.
  Кісточка розбирала цю інструкцію, але кодогенерація відмовляла
  ceUnknownName на слові `cs`: серед операндів зналися лише 64/32/16/8-
  бітові регістри загального призначення. Тут перевіряються обидва напрямки
  mov, усі шість сегментів і те, що зчитане значення справді доходить до
  змінної та до арифметики.

  cs (0x33) і ss (0x2b) у 64-бітному Linux однакові для обох компіляторів -
  харнес звіряє FPC і Кісточку на тій самій машині. }
program kernel_asm_segment;

{$mode fpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

var
  CodeSel, DataSel, StackSel, FsSel, GsSel, EsSel: Word;
  Sum: LongInt;

begin
  asm
    mov ax, cs
    mov CodeSel, ax
    mov ax, ds
    mov DataSel, ax
    mov ax, ss
    mov StackSel, ax
    mov ax, fs
    mov FsSel, ax
    mov ax, gs
    mov GsSel, ax
    mov ax, es
    mov EsSel, ax
  end ['RAX'];

  WriteLn(CodeSel, ' ', DataSel, ' ', StackSel, ' ', FsSel, ' ', GsSel,
    ' ', EsSel);

  { Зчитане через asm значення мусить бути звичайним числом: cs і ss мають
    рівень привілеїв 3, тож молодші два біти - одиниці. }
  Sum := 0;
  if (CodeSel and 3) = 3 then
    Sum := Sum + 1;
  if (StackSel and 3) = 3 then
    Sum := Sum + 1;
  WriteLn('rpl3=', Sum);

  { Зворотний напрямок: mov sreg, r16 тим самим значенням - це no-op,
    але саме він перевіряє кодування 8E /r і те, що програма після нього
    жива. }
  asm
    mov ax, fs
    mov fs, ax
    mov ax, gs
    mov gs, ax
    mov ax, es
    mov es, ax
  end ['RAX'];
  WriteLn('roundtrip ok');

  Halt(12);
end.
