{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `assembler; nostackframe` без явного `ret`: генератор дописує повернення.

  Стіна збірки ядра: `kernel/src/wsm.rtc.pas` має

      function CmosRead(Reg: Byte): Byte; assembler; nostackframe;
      asm
        mov al, dil
        out 70h, al
        in al, 71h
      end;

  Тіло закінчується на `in`, без `ret`, бо FPC дописує повернення сам. Кісточка
  не дописувала: образ збирався, а керування провалювалось у наступну routine -
  програма падала. Це не відмова, а тихо неправильний образ, тобто найгірший
  різновид розбіжності.

  Що перевіряється:

  - routine без явного `ret` повертає керування (і значення) так само, як з `ret`;
  - procedure без параметрів теж повертається;
  - явний `ret` у тілі лишається дозволеним (дописаний стоїть недосяжним);
  - параметр приходить у тому самому регістрі, що й у FPC: перший - у edi
    (для CmosRead це `dil`), другий - у esi;
  - кілька викликів поспіль не псують одне одного.

  Межа: тіло - лише профіль, який Кісточка кодує (безоперандні команди, `jmp
  @мітка` і двоперандні `mov`/`in`/`out`), і беруться лише летючі регістри
  (rax, rcx, rdx, rsi, rdi) - не callee-saved. Привілейовані `in`/`out` тут не
  викликаються: фікстура виконується в просторі користувача.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_nostackframe_return;

{ Перший аргумент - у edi, тіло без `ret`. }
function Passthrough(Value: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, edi
end;

{ Другий аргумент - в esi. }
function Second(First, SecondValue: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, esi
end;

function Constant: LongInt; assembler; nostackframe;
asm
  mov eax, 42
end;

{ Явний `ret` лишається дозволеним. }
function WithRet(Value: LongInt): LongInt; assembler; nostackframe;
asm
  mov eax, edi
  ret
end;

procedure Touch; assembler; nostackframe;
asm
  cld
end;

var
  I, Sum: LongInt;

begin
  WriteLn(Passthrough(7));
  WriteLn(Constant);
  WriteLn(WithRet(9));
  Touch;
  Sum := 0;
  for I := 1 to 3 do
    Sum := Sum + Passthrough(I);
  WriteLn(Sum);
  WriteLn(Second(1, 2));
  Halt(0);
end.
