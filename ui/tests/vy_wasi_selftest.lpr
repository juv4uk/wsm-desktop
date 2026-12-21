{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест хоста WASI P1 (vy_wasi) на модулях, зібраних вручну в байтах. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program vy_wasi_selftest;

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_wasm, vy_wasi, wsm_wasi_files;

var
  Checks, Failures: LongInt;
  Inst: TWasmInst;
  H: TWasiHost;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function Hx(const S: string): AnsiString;
var
  K, V, N: LongInt;
  C: Char;
begin
  Result := '';
  V := 0;
  N := 0;
  for K := 1 to Length(S) do
  begin
    C := S[K];
    case C of
      '0'..'9': V := V * 16 + Ord(C) - 48;
      'A'..'F': V := V * 16 + Ord(C) - 55;
      'a'..'f': V := V * 16 + Ord(C) - 87;
    else
      Continue;
    end;
    Inc(N);
    if N = 2 then
    begin
      Result := Result + Char(V);
      V := 0;
      N := 0;
    end;
  end;
end;

const
  { wasi_snapshot_preview1 }
  Wasi = '77 61 73 69 5F 73 6E 61 70 73 68 6F 74 5F 70 72 65 76 69 65 77 31 ';
  Head = '00 61 73 6D 01 00 00 00 ';
  Types = '01 10 03 60 04 7F 7F 7F 7F 01 7F 60 01 7F 00 60 00 00 ';
  Imports = '02 46 02 16 ' + Wasi + '08 66 64 5F 77 72 69 74 65 00 00 ' +
    '16 ' + Wasi + '09 70 72 6F 63 5F 65 78 69 74 00 01 ';
  Rest = '03 02 01 02 05 03 01 00 01 ' +
    '07 13 02 06 5F 73 74 61 72 74 00 02 06 6D 65 6D 6F 72 79 02 00 ';
  Data = '0B 16 02 00 41 00 0B 08 08 00 00 00 03 00 00 00 00 41 08 0B 03 68 69 0A ';

var
  Err: string;
  Good: AnsiString;

function DecodeLe64(const Bytes: AnsiString): QWord;
var
  I: LongInt;
begin
  Result := 0;
  if Length(Bytes) <> 8 then Exit;
  for I := 0 to 7 do
    Result := Result or (QWord(Byte(Bytes[I + 1])) shl (I * 8));
end;

procedure TestFdSeekAbi;
var
  Root, FileName: string;
  Contents, Raw: AnsiString;
  Data: RawByteString;
  Stream: TFileStream;
  Fd, HostId, K: LongInt;
  Args: array[0..3] of QWord;
  Res: QWord;
  Trap: TWasmTrap;
begin
  Root := '/tmp/vy-wasi-fd-seek-selftest';
  ForceDirectories(Root);
  FileName := IncludeTrailingPathDelimiter(Root) + 'seek.txt';
  Contents := 'abcdef';
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    Stream.WriteBuffer(Contents[1], Length(Contents));
  finally
    Stream.Free;
  end;

  H := Default(TWasiHost);
  Check('fd_seek: хост видав теку', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'seek.txt');
  Check('fd_seek: файл відкрито', Fd >= 3);
  Inst := Default(TWasmInst);
  SetLength(Inst.Mem, 64);
  HostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_seek');

  { fd_seek(fd, offset:i64, whence:i32, newoffset:i32*). Offset 2 -
    безпосереднє 64-бітне значення, не вказівник на гостьову пам'ять. }
  Args[0] := QWord(Fd);
  Args[1] := 2;
  Args[2] := 0;
  Args[3] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: абсолютне зміщення прийняте', (Trap = wtNone) and (Res = 0));
  Check('fd_seek: newoffset записано як i64',
    WasmMemRead(Inst, 16, 8, Raw) and (DecodeLe64(Raw) = 2));

  { CUR з від'ємним i64 offset перевіряє знакове трактування ABI. }
  Args[1] := QWord(Int64(-1));
  Args[2] := 1;
  Args[3] := 24;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: від' + #39 + 'ємне відносне зміщення', (Trap = wtNone) and (Res = 0));
  Check('fd_seek: повернуто нову позицію 1',
    WasmMemRead(Inst, 24, 8, Raw) and (DecodeLe64(Raw) = 1));

  { Непридатний вказівник не повинен змінити позицію файла. }
  Args[1] := 0;
  Args[2] := 0;
  Args[3] := 60;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: хибний newoffset pointer дає EFAULT',
    (Trap = wtNone) and (Res = 21));
  K := WasiFileRead(H.Files, Fd, 1, Data);
  Check('fd_seek: EFAULT не змінив позицію файла', (K = 1) and (Data = 'b'));

  WasiFileClose(H.Files, Fd);
  WasiFilesCloseAll(H.Files);
  DeleteFile(FileName);
  RemoveDir(Root);
end;

procedure TestStdinAbi;
var
  HostId: LongInt;
  Args: array[0..3] of QWord;
  Res: QWord;
  Trap: TWasmTrap;
  Raw: AnsiString;
begin
  H := Default(TWasiHost);
  H.StdinBytes := 'A' + #0 + #255;
  Inst := Default(TWasmInst);
  SetLength(Inst.Mem, 64);
  HostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_read');
  Check('fd_read: stdin доступний без файлової теки', HostId > 0);
  Check('fd_read: iovec записано',
    WasmMemWrite(Inst, 0, Hx('20 00 00 00 03 00 00 00')));
  Args[0] := 0; Args[1] := 0; Args[2] := 1; Args[3] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_read: збережено NUL та байт FF',
    (Trap = wtNone) and (Res = 0) and
    WasmMemRead(Inst, 32, 3, Raw) and (Raw = H.StdinBytes));
  Check('fd_read: повернено три байти',
    WasmMemRead(Inst, 16, 4, Raw) and (Raw = Hx('03 00 00 00')));
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_read: EOF повертає нуль',
    (Trap = wtNone) and (Res = 0) and (H.StdinPos = 3) and
    WasmMemRead(Inst, 16, 4, Raw) and (Raw = Hx('00 00 00 00')));
  WasiFilesCloseAll(H.Files);
end;

procedure TestFdFdstatAbi;
var
  Root, FileName: string;
  Contents, Raw: AnsiString;
  Stream: TFileStream;
  Fd, HostId, FdTellHostId: LongInt;
  Args: array[0..1] of QWord;
  Res: QWord;
  Trap: TWasmTrap;
begin
  Root := '/tmp/vy-wasi-fd-fdstat-selftest';
  ForceDirectories(Root);
  FileName := IncludeTrailingPathDelimiter(Root) + 'stat.txt';
  Contents := 'abc';
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    Stream.WriteBuffer(Contents[1], Length(Contents));
  finally
    Stream.Free;
  end;

  H := Default(TWasiHost);
  H.Files.Root := Root;
  Check('fd_tell: запис кореня без видачі не дає capability',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('path_open: запис кореня без видачі не дає capability',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  H.Files.Root := '';
  Inst := Default(TWasmInst);
  SetLength(Inst.Mem, 64);
  HostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_fdstat_get');
  Check('fd_fdstat_get є базовим імпортом', HostId > 0);
  Check('fd_tell без виданої теки не резолвиться',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);

  Args[0] := 1;
  Args[1] := 0;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('stdout fdstat: успіх', (Trap = wtNone) and (Res = 0));
  Check('stdout fdstat: character device і лише FD_WRITE',
    WasmMemRead(Inst, 0, 24, Raw) and (Length(Raw) = 24) and
    (Byte(Raw[1]) = 2) and (DecodeLe64(Copy(Raw, 9, 8)) = 64));

  Args[0] := 0;
  Args[1] := 0;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('stdin fdstat: FD_READ без FD_WRITE',
    (Trap = wtNone) and (Res = 0) and
    WasmMemRead(Inst, 0, 24, Raw) and
    (Raw = Hx('02 00 00 00 00 00 00 00 02 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00')));

  Check('хост видає теку', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'stat.txt');
  Check('файл отримує дескриптор', Fd >= 3);
  FdTellHostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell');
  Check('fd_tell видано разом із файловою текою', FdTellHostId > 0);

  Args[0] := QWord(Fd);
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('файловий fdstat: успіх', (Trap = wtNone) and (Res = 0));
  Check('filetype regular file та нульове padding',
    WasmMemRead(Inst, 16, 24, Raw) and (Length(Raw) = 24) and
    (Byte(Raw[1]) = 4) and (Copy(Raw, 2, 7) = StringOfChar(#0, 7)));
  Check('rights_base = FD_READ | FD_SEEK | FD_TELL',
    DecodeLe64(Copy(Raw, 9, 8)) = 38);
  Check('rights_inheriting порожній',
    Copy(Raw, 17, 8) = StringOfChar(#0, 8));

  Check('fd_tell: файл переміщено на позицію 2',
    WasiFileSeek(H.Files, Fd, 2, 0) = 0);
  Args[0] := QWord(Fd);
  Args[1] := 32;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell: повертає поточну позицію', (Trap = wtNone) and (Res = 0) and
    WasmMemRead(Inst, 32, 8, Raw) and (DecodeLe64(Raw) = 2));

  Args[1] := 60;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell: хибний вказівник дає EFAULT',
    (Trap = wtNone) and (Res = 21));

  Args[0] := WasiFdMax;
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('невідомий дескриптор: EBADF', (Trap = wtNone) and (Res = 8));

  Args[0] := QWord(Fd);
  Args[1] := 60;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('fdstat за межею пам''яті: EFAULT',
    (Trap = wtNone) and (Res = 21));

  Check('закриття файлового дескриптора', WasiFileClose(H.Files, Fd) = 0);
  Args[0] := QWord(Fd);
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('закритий дескриптор: EBADF', (Trap = wtNone) and (Res = 8));
  Args[1] := 32;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell для закритого дескриптора: EBADF',
    (Trap = wtNone) and (Res = 8));

  WasiFilesCloseAll(H.Files);
  DeleteFile(FileName);
  RemoveDir(Root);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_wasi_selftest --selftest');
    Halt(2);
  end;

  { _start: fd_write(1, iov@0, 1, &nw@20); drop; proc_exit(3). iov -> "hi\n"@8 }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 13 01 11 00 41 01 41 00 41 01 41 14 10 00 1A 41 03 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('hello: запуск без помилки', Err = '');
  Check('hello: stdout "hi\n"', H.Out = 'hi' + #10);
  Check('hello: stderr порожній', H.Err = '');
  Check('hello: proc_exit(3) дає код 3', H.Exited and (H.ExitCode = 3));

  { fd 5 не існує: fd_write повертає ErrBadF=8, модуль виходить з цим кодом }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 10 01 0E 00 41 05 41 00 41 01 41 14 10 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('fd 5: вивід не пишеться, код виходу 8 (EBADF)', (Err = '') and (H.Out = '') and (H.ExitCode = 8));

  { fd 2 іде в stderr }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 13 01 11 00 41 02 41 00 41 01 41 14 10 00 1A 41 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('fd 2: вивід у stderr, не в stdout', (Err = '') and (H.Err = 'hi' + #10) and (H.Out = ''));

  { iovec за межею пам'яті: EFAULT=21 }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 12 01 10 00 41 01 41 FF FF 03 41 01 41 14 10 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('iovec поза пам''яттю: EFAULT, нічого не записано', (Err = '') and (H.Out = '') and (H.ExitCode = 21));

  { імпорт поза allowlist (path_open) не видається }
  Good := Hx(Head + '01 04 01 60 00 00 02 24 01 16 ' + Wasi + '09 70 61 74 68 5F 6F 70 65 6E 00 00 ' +
    '03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 01 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('path_open не в allowlist: модуль не створюється', Pos('path_open', Err) > 0);

  { чужий модуль імпортів теж не отримує }
  Good := Hx(Head + '01 04 01 60 00 00 02 0B 01 03 65 6E 76 03 66 6F 6F 00 00 ' +
    '03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 01 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('env.foo не видається', Pos('env.foo', Err) > 0);

  { без _start }
  Good := Hx(Head + '01 04 01 60 00 00 03 02 01 00 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('без _start: зрозуміла відмова', Pos('_start', Err) > 0);

  { паливо зупиняє нескінченний цикл і тут }
  Good := Hx(Head + '01 04 01 60 00 00 03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 00 ' +
    '0A 09 01 07 00 03 40 0C 00 0B 0B');
  Err := WasiRun(Good, [], 5000, Inst, H);
  Check('нескінченний _start зупиняє паливо', Pos('паливо', Err) > 0);

  TestFdSeekAbi;
  TestFdFdstatAbi;
  TestStdinAbi;

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASI_SELFTEST_OK');
end.
