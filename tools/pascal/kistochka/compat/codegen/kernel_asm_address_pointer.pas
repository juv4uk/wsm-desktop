{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Адреса асемблерної routine БЕЗ cdecl як просте значення Pointer.

  Стіна збірки ядра: kernel/src/wsm.kernel_irq.pas бере адресу обробника

      procedure WsmException0; assembler; nostackframe; public name '...';

  і кладе її в шлюз IDT: `InstallGate(0, @WsmException0, Selector)`, де
  параметр - `Handler: Pointer`. Конвенція виклику тут ні до чого: адресу
  ніхто не викликає через процедурний тип, вона лише пишеться в поле шлюзу.

  Тому `@` asm-routine без cdecl тепер дає звичайний Pointer, а відмова
  лишилася там, де адреса стає процедурним значенням: присвоєння в процедурну
  змінну (`refuse_proctype_asm`) і передача в параметр процедурного типу -
  ceUnsupported.

  Що перевіряється: адреса лягає в Pointer-змінну, у поле запису й у
  Pointer-параметр; дві різні routine дають різні адреси, та сама - ту саму;
  адреса не nil. Виклик через cdecl-процедурний тип лишається на своїй
  фікстурі kernel_asm_cdecl_address.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_address_pointer;

type
  TGate = record
    Handler: Pointer;
    Selector: Word;
  end;

var
  A, B, C: Pointer;
  Gate: TGate;

procedure Handler0; assembler; nostackframe;
asm
  cli
end;

procedure Handler1; assembler; nostackframe;
asm
  sti
end;

procedure Install(Handler: Pointer; Selector: Word);
begin
  Gate.Handler := Handler;
  Gate.Selector := Selector;
end;

begin
  A := @Handler0;
  B := @Handler1;
  if A = nil then Halt(1);
  if B = nil then Halt(2);
  if A = B then Halt(3);
  C := @Handler0;
  if C <> A then Halt(4);
  Install(@Handler1, 8);
  if Gate.Handler <> B then Halt(5);
  if Gate.Selector <> 8 then Halt(6);
  WriteLn('ok');
  Halt(0);
end.
