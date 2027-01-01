{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Нетипізований `var`-параметр в асемблерній підпрограмі: `procedure
  InvEptSingle(var Descriptor); assembler; nostackframe;`.

  Стіна збірки ядра: `kernel/src/wsm.vmx.pas:224` має саме такий заголовок
  (invept бере адресу дескриптора EPT). FPC 3.2.2 приймає його й передає
  адресу в першому регістрі System V (`mov rax, rdi` повертає @X); Кісточка
  відмовляла `ceUnsupported` на нетипізованому параметрі, тож `wsm.vmx` не
  кодогенерувався.

  Що перевіряється:

  - нетипізований `var`-параметр асемблерної підпрограми приймає будь-яку
    змінну: глобальну, локальну, елемент масиву, поле запису;
  - адреса приходить у rdi (перший аргумент), значення - у пам'яті за нею;
  - типізований `var`-параметр асемблерної підпрограми (без cdecl) теж
    передається адресою в тому самому регістрі;
  - виклик змінює змінну викликача, як у FPC;
  - функція з нетипізованим `var` повертає значення в rax.

  Межа: тіло - лише профіль, який Кісточка кодує (`mov` із пам'яттю, `add`,
    безоперандні команди), регістри летючі. Нетипізований параметр
    приймається лише в асемблерній підпрограмі; у звичайній - і далі
    відмова (`ceUnsupported`), бо її тіло мусило б знати розкладку.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode objfpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_untyped_var_param;

type
  TBox = record
    Value: QWord;
    Pad: QWord;
  end;

var
  Global: QWord;
  Arr: array[0..1] of QWord;
  Box: TBox;

{ Нетипізований var: адреса в rdi, збільшує QWord за нею. }
procedure Bump(var X); assembler; nostackframe;
asm
  mov rax, [rdi]
  add rax, 1
  mov [rdi], rax
end;

{ Нетипізований var у функції: повертає саму адресу. }
function AddrOf(var X): QWord; assembler; nostackframe;
asm
  mov rax, rdi
end;

{ Типізований var без cdecl - теж адреса в rdi. }
procedure AddTen(var Y: QWord); assembler; nostackframe;
asm
  mov rax, [rdi]
  add rax, 10
  mov [rdi], rax
end;

{ Виклик із локальною змінною в рамці. }
function BumpLocal(Start: QWord): QWord;
var
  Local: QWord;
begin
  Local := Start;
  Bump(Local);
  Bump(Local);
  Result := Local;
end;

begin
  Global := 5;
  Bump(Global);
  WriteLn(Global);
  AddTen(Global);
  WriteLn(Global);
  WriteLn(AddrOf(Global) = QWord(@Global));

  Arr[0] := 100;
  Arr[1] := 200;
  Bump(Arr[1]);
  WriteLn(Arr[0]);
  WriteLn(Arr[1]);

  Box.Value := 40;
  Box.Pad := 7;
  Bump(Box.Value);
  AddTen(Box.Value);
  WriteLn(Box.Value);
  WriteLn(Box.Pad);

  WriteLn(BumpLocal(9));
  Halt(0);
end.
