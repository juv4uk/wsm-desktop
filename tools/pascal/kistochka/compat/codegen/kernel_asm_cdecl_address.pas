{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `cdecl; assembler; nostackframe` з параметрами, і адреса такої routine в
  процедурній змінній.

  Стіна збірки ядра: `kernel/src/wsm.rtc.pas` брав адресу асемблерної routine

      function CmosRead(Reg: Byte): Byte; assembler; nostackframe;

  і передавав її як `TWsmRtcReadRegister` (`WsmRtcReadWithReader(@CmosRead, ...)`).
  Кісточка відмовляла `ceUnsupported` на `@CmosRead`: адреса асемблерної
  routine без `cdecl` - це інша конвенція виклику, тож виклик через покажчик
  поклав би аргументи в стек, а тіло читає регістри.

  Дві частини тієї самої межі:

  - `cdecl; assembler; nostackframe` із параметром відмовляв сам по собі:
    для `cdecl` генератор заводив слот рамки на кожен параметр, а асемблерна
    гілка вимагає, щоб рамки не було (`FrameSlots > Ord(IsFunction)`). Тепер
    `cdecl`-параметри асемблерної routine слотів не займають: прологу, який
    копіював би їх у рамку, немає, а аргументи приходять у регістрах System V.
  - з явним `cdecl` адреса routine вже проходить наявну межу `IsCdecl`, тож
    `@CmosRead` із типом `function(Reg: Byte): Byte; cdecl` кодується.

  Що перевіряється:

  - перший аргумент приходить у `dil`/`edi`, другий - в `esi`, як у FPC;
  - routine без `ret` повертає керування (дописаний `ret`) і значення в `al`/`eax`;
  - адреса routine лягає в процедурну змінну (`R := @AsmReadByte`) і в
    параметр процедурного типу, і виклик через покажчик дає той самий результат,
    що прямий;
  - кілька викликів через покажчик у циклі не псують лічильник і покажчик.

  Межа: тіло - лише профіль, який Кісточка кодує (безоперандні команди й
  двоперандні `mov`/`add`), і беруться лише летючі регістри (rax, rcx, rdx, rsi,
  rdi). Адреса асемблерної routine БЕЗ `cdecl` лишається відмовою Кісточки -
  це навмисне, і фікстура цього не розширює.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_cdecl_address;

type
  TReader = function(Reg: Byte): Byte; cdecl;
  TAdder = function(A, B: LongInt): LongInt; cdecl;

{ Перший аргумент - у dil, тіло без `ret`. }
function AsmReadByte(Reg: Byte): Byte; cdecl; assembler; nostackframe;
asm
  mov al, dil
end;

{ Другий аргумент - в esi. }
function AsmAdd(A, B: LongInt): LongInt; cdecl; assembler; nostackframe;
asm
  mov eax, edi
  add eax, esi
end;

procedure AsmTouch(Value: LongInt); cdecl; assembler; nostackframe;
asm
  mov ecx, edi
end;

function CallReader(R: TReader; Reg: Byte): Byte;
begin
  CallReader := R(Reg);
end;

function CallAdder(A: TAdder; X, Y: LongInt): LongInt;
begin
  CallAdder := A(X, Y);
end;

var
  Reader: TReader;
  Adder: TAdder;
  I, Sum: LongInt;

begin
  WriteLn(AsmReadByte(65));
  WriteLn(AsmAdd(2, 3));
  AsmTouch(7);
  Reader := @AsmReadByte;
  Adder := @AsmAdd;
  WriteLn(Reader(90));
  WriteLn(CallReader(@AsmReadByte, 66));
  WriteLn(CallAdder(Adder, 40, 2));
  Sum := 0;
  for I := 1 to 4 do
    Sum := Sum + CallAdder(@AsmAdd, I, I);
  WriteLn(Sum);
  Halt(0);
end.
