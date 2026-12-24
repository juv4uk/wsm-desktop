{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Програма створює файл у робочій теці.

  Рушій диференційної звірки порівнює не лише stdout і код виходу, а й те, що
  програма лишила по собі: перелік створених файлів і їхні байти. Ця фікстура
  дає тій перевірці справжній предмет — без неї порівняння файлів доводили б
  лише підставні компілятори в самотесті.

  Запис у файл у підмножині Кісточки не є мовною конструкцією (Rewrite і
  BlockWrite немає), тож файл створюється трьома сисколами в asm — так само,
  як kernel_file_type.pas створює свій пробний файл. Шлях відносний: рушій
  запускає обидві програми в окремих свіжих теках, і файл не тече в дерево. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}{$asmmode intel}
program kernel_created_file;

const
  OutPath: PChar = 'created_probe.bin';
  Payload: PChar = 'created-by-fixture';
  PayloadBytes = 18;

{ Три сисколи: open(O_WRONLY|O_CREAT|O_TRUNC, 0644), write, close. Аргументи
  cdecl — у rdi, rsi, rdx, як у System V. }
function SysOpenWrite(Path: PChar): LongInt; cdecl; assembler; nostackframe;
asm
  mov rsi, 577
  mov rdx, 420
  mov rax, 2
  syscall
  ret
end;

function SysWrite(Fd: LongInt; Buf: PChar; Len: LongInt): LongInt; cdecl; assembler; nostackframe;
asm
  mov rax, 1
  syscall
  ret
end;

function SysClose(Fd: LongInt): LongInt; cdecl; assembler; nostackframe;
asm
  mov rax, 3
  syscall
  ret
end;

var
  Fd: LongInt;
  Written: LongInt;
begin
  Fd := SysOpenWrite(OutPath);
  if Fd < 0 then Halt(10);
  Written := SysWrite(Fd, Payload, PayloadBytes);
  SysClose(Fd);
  if Written <> PayloadBytes then Halt(11);
  WriteLn('created=', Written);
end.
