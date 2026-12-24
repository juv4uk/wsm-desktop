{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Нетипізований файл `file` у підмножині Кісточки.

  Стіна самозбірки: `kistochka_kernel_report.pas` читає джерело через
  нетипізований файл -

      F: file;
      AssignFile(F, Path);
      Reset(F, 1);          (у прикладі - між директивами I- та I+)
      if IOResult <> 0 then Exit;
      BlockRead(F, Buf, ChunkBytes, Got);
      CloseFile(F);

  Доти Кісточка на `F: file` відмовляла `ceUnsupported`: типу `file` у
  підмножині не було, як і `AssignFile`/`Reset`/`BlockRead`/`CloseFile`/
  `IOResult`. FPC той самий код приймає й виконує.

  Тепер `file` - це змінна з дескриптором (fd+1, 0 - закритий), розміром
  запису й буфером шляху (272 байти). Операції - сисколи open/read/close,
  як у драйвера та в kistochka_koi8u_literals.pas:

  - Assign(F, Name) / AssignFile - копіює шлях (AnsiString або ShortString),
    закриває файл, ставить розмір запису 128, як у FPC;
  - Reset(F [, RecSize]) - open(2) на читання; IOResult - 0 або додатний
    код помилки (2 - файла немає), як у FPC;
  - BlockRead(F, Buf, Count [, Got]) - read(2) на Count записів; Got -
    скільки повних записів прочитано (байтів div розмір запису);
  - Close(F) / CloseFile - close(2); IOResult = 0;
  - IOResult - останній результат; читання скидає його в нуль.

  Файл для читання фікстура створює сама - трьома сисколами в asm, бо
  ParamStr і запису файлів у підмножині немає (так само, як драйвер
  читає /proc/self/cmdline замість ParamStr).

  IOResult читається в змінну до будь-якого WriteLn: у FPC запис у
  stdout після I+ сам перевіряє стан вводу-виводу й падає з
  runtime error 2, якщо його не прочитати й не скинути раніше.

  Межі: лише нетипізований `file` (не `file of T`), лише читання
  (Rewrite/BlockWrite немає), шлях - AnsiString або ShortString, буфер
  BlockRead - масив. Порівнюється весь stdout побайтово й код виходу. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}{$asmmode intel}
program kernel_file_type;

const
  ProbePath: PChar = '/tmp/kernel_file_type_probe.dat';
  ProbeData: PChar = '0123456789';
  MissingPath = '/tmp/kernel_file_type_missing_xyz';

{ Три сисколи, якими фікстура кладе пробний файл: open(O_CREAT),
  write, close. Аргументи cdecl - у rdi, rsi, rdx, як у System V. }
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
  F: file;
  Buf: array[0..255] of Byte;
  Got, Fd, Written, R: LongInt;
  Path: string;
  Short: ShortString;

begin
  { Пробний файл: 10 байтів '0123456789'. }
  Fd := SysOpenWrite(ProbePath);
  if Fd < 0 then Halt(10);
  Written := SysWrite(Fd, ProbeData, 10);
  SysClose(Fd);
  if Written <> 10 then Halt(11);

  { AnsiString-шлях, розмір запису 4: 10 байтів - це 2 повні записи. }
  Path := '/tmp/kernel_file_type_probe.dat';
  AssignFile(F, Path);
  {$I-}
  Reset(F, 4);
  R := IOResult;
  {$I+}
  WriteLn('reset io=', R);
  Got := -1;
  BlockRead(F, Buf, 4, Got);
  R := IOResult;
  WriteLn('read1 got=', Got, ' io=', R, ' b0=', Buf[0]);
  Got := -1;
  BlockRead(F, Buf, 4, Got);
  R := IOResult;
  WriteLn('read2 got=', Got, ' io=', R);
  CloseFile(F);
  R := IOResult;
  WriteLn('close io=', R);

  { ShortString-шлях і форма BlockRead без Got. }
  Short := '/tmp/kernel_file_type_probe.dat';
  Assign(F, Short);
  {$I-}
  Reset(F, 1);
  R := IOResult;
  {$I+}
  WriteLn('reset2 io=', R);
  Got := -1;
  BlockRead(F, Buf, 10, Got);
  R := IOResult;
  WriteLn('read3 got=', Got, ' io=', R, ' b9=', Buf[9]);
  Got := -1;
  BlockRead(F, Buf, 3, Got);
  R := IOResult;
  WriteLn('read4 got=', Got, ' io=', R);
  Close(F);
  R := IOResult;
  WriteLn('close2 io=', R);

  { Reset без розміру запису: 128 байтів, як у FPC. 10 байтів - 0 записів. }
  AssignFile(F, Path);
  {$I-}
  Reset(F);
  R := IOResult;
  {$I+}
  WriteLn('reset3 io=', R);
  Got := -1;
  BlockRead(F, Buf, 1, Got);
  R := IOResult;
  WriteLn('read5 got=', Got, ' io=', R);
  CloseFile(F);

  { Файла немає: IOResult - код помилки, повторне читання - нуль. }
  AssignFile(F, MissingPath);
  {$I-}
  Reset(F, 1);
  R := IOResult;
  {$I+}
  WriteLn('missing io=', R);
  R := IOResult;
  WriteLn('missing again=', R);
end.
