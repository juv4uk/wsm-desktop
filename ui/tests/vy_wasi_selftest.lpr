{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест хоста WASI P1 (vy_wasi) на модулях, з╕браних вручну в байтах. }
{$mode objfpc}{$H+}
program vy_wasi_selftest;

uses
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
  Check('fd_seek: '#$C8#$CF#$D3#$D4' '#$D7#$C9#$C4#$C1#$D7' '#$D4#$C5#$CB#$D5'', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'seek.txt');
  Check('fd_seek: '#$C6#$C1#$CA#$CC' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', Fd >= 3);
  Inst := Default(TWasmInst);
  SetLength(Inst.Mem, 64);
  HostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_seek');

  { fd_seek(fd, offset:i64, whence:i32, newoffset:i32*). Offset 2 -
    безпосередн╓ 64-б╕тне значення, не вказ╕вник на гостьову пам'ять. }
  Args[0] := QWord(Fd);
  Args[1] := 2;
  Args[2] := 0;
  Args[3] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C5' '#$DA#$CD#$A6#$DD#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C5'', (Trap = wtNone) and (Res = 0));
  Check('fd_seek: newoffset '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF' '#$D1#$CB' i64',
    WasmMemRead(Inst, 16, 8, Raw) and (DecodeLe64(Raw) = 2));

  { CUR з в╕д'╓мним i64 offset перев╕ря╓ знакове трактування ABI. }
  Args[1] := QWord(Int64(-1));
  Args[2] := 1;
  Args[3] := 24;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: '#$D7#$A6#$C4'' + #39 + #$A4#$CD#$CE#$C5' '#$D7#$A6#$C4#$CE#$CF#$D3#$CE#$C5' '#$DA#$CD#$A6#$DD#$C5#$CE#$CE#$D1'', (Trap = wtNone) and (Res = 0));
  Check('fd_seek: '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$CF' '#$CE#$CF#$D7#$D5' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0' 1',
    WasmMemRead(Inst, 24, 8, Raw) and (DecodeLe64(Raw) = 1));

  { Непридатний вказ╕вник не повинен зм╕нити позиц╕ю файла. }
  Args[1] := 0;
  Args[2] := 0;
  Args[3] := 60;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 4, Res);
  Check('fd_seek: '#$C8#$C9#$C2#$CE#$C9#$CA' newoffset pointer '#$C4#$C1#$A4' EFAULT',
    (Trap = wtNone) and (Res = 21));
  K := WasiFileRead(H.Files, Fd, 1, Data);
  Check('fd_seek: EFAULT '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0' '#$C6#$C1#$CA#$CC#$C1'', (K = 1) and (Data = 'b'));

  WasiFileClose(H.Files, Fd);
  WasiFilesCloseAll(H.Files);
  DeleteFile(FileName);
  RemoveDir(Root);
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
  Check('fd_tell: '#$DA#$C1#$D0#$C9#$D3' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$C2#$C5#$DA' '#$D7#$C9#$C4#$C1#$DE#$A6' '#$CE#$C5' '#$C4#$C1#$A4' capability',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('path_open: '#$DA#$C1#$D0#$C9#$D3' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$C2#$C5#$DA' '#$D7#$C9#$C4#$C1#$DE#$A6' '#$CE#$C5' '#$C4#$C1#$A4' capability',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  H.Files.Root := '';
  Inst := Default(TWasmInst);
  SetLength(Inst.Mem, 64);
  HostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_fdstat_get');
  Check('fd_fdstat_get '#$A4' '#$C2#$C1#$DA#$CF#$D7#$C9#$CD' '#$A6#$CD#$D0#$CF#$D2#$D4#$CF#$CD'', HostId > 0);
  Check('fd_tell '#$C2#$C5#$DA' '#$D7#$C9#$C4#$C1#$CE#$CF#$A7' '#$D4#$C5#$CB#$C9' '#$CE#$C5' '#$D2#$C5#$DA#$CF#$CC#$D7#$C9#$D4#$D8#$D3#$D1'',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);

  Args[0] := 1;
  Args[1] := 0;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('stdout fdstat: '#$D5#$D3#$D0#$A6#$C8'', (Trap = wtNone) and (Res = 0));
  Check('stdout fdstat: character device '#$A6' '#$CC#$C9#$DB#$C5' FD_WRITE',
    WasmMemRead(Inst, 0, 24, Raw) and (Length(Raw) = 24) and
    (Byte(Raw[1]) = 2) and (DecodeLe64(Copy(Raw, 9, 8)) = 64));

  Args[0] := 0;
  Args[1] := 0;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('stdin '#$C2#$C5#$DA' '#$D2#$C5#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$A7': EBADF', (Trap = wtNone) and (Res = 8));

  Check(#$C8#$CF#$D3#$D4' '#$D7#$C9#$C4#$C1#$A4' '#$D4#$C5#$CB#$D5'', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'stat.txt');
  Check(#$C6#$C1#$CA#$CC' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$C4#$C5#$D3#$CB#$D2#$C9#$D0#$D4#$CF#$D2'', Fd >= 3);
  FdTellHostId := WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell');
  Check('fd_tell '#$D7#$C9#$C4#$C1#$CE#$CF' '#$D2#$C1#$DA#$CF#$CD' '#$A6#$DA' '#$C6#$C1#$CA#$CC#$CF#$D7#$CF#$C0' '#$D4#$C5#$CB#$CF#$C0'', FdTellHostId > 0);

  Args[0] := QWord(Fd);
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check(#$C6#$C1#$CA#$CC#$CF#$D7#$C9#$CA' fdstat: '#$D5#$D3#$D0#$A6#$C8'', (Trap = wtNone) and (Res = 0));
  Check('filetype regular file '#$D4#$C1' '#$CE#$D5#$CC#$D8#$CF#$D7#$C5' padding',
    WasmMemRead(Inst, 16, 24, Raw) and (Length(Raw) = 24) and
    (Byte(Raw[1]) = 4) and (Copy(Raw, 2, 7) = StringOfChar(#0, 7)));
  Check('rights_base = FD_READ | FD_SEEK | FD_TELL',
    DecodeLe64(Copy(Raw, 9, 8)) = 38);
  Check('rights_inheriting '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'',
    Copy(Raw, 17, 8) = StringOfChar(#0, 8));

  Check('fd_tell: '#$C6#$C1#$CA#$CC' '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CF' '#$CE#$C1' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0' 2',
    WasiFileSeek(H.Files, Fd, 2, 0) = 0);
  Args[0] := QWord(Fd);
  Args[1] := 32;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell: '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$D4#$CF#$DE#$CE#$D5' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0'', (Trap = wtNone) and (Res = 0) and
    WasmMemRead(Inst, 32, 8, Raw) and (DecodeLe64(Raw) = 2));

  Args[1] := 60;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell: '#$C8#$C9#$C2#$CE#$C9#$CA' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$C4#$C1#$A4' EFAULT',
    (Trap = wtNone) and (Res = 21));

  Args[0] := WasiFdMax;
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C4#$C5#$D3#$CB#$D2#$C9#$D0#$D4#$CF#$D2': EBADF', (Trap = wtNone) and (Res = 8));

  Args[0] := QWord(Fd);
  Args[1] := 60;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check('fdstat '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D0#$C1#$CD''''#$D1#$D4#$A6': EFAULT',
    (Trap = wtNone) and (Res = 21));

  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$C6#$C1#$CA#$CC#$CF#$D7#$CF#$C7#$CF' '#$C4#$C5#$D3#$CB#$D2#$C9#$D0#$D4#$CF#$D2#$C1'', WasiFileClose(H.Files, Fd) = 0);
  Args[0] := QWord(Fd);
  Args[1] := 16;
  Trap := WasiCall(@H, @Inst, HostId, @Args[0], 2, Res);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$C4#$C5#$D3#$CB#$D2#$C9#$D0#$D4#$CF#$D2': EBADF', (Trap = wtNone) and (Res = 8));
  Args[1] := 32;
  Trap := WasiCall(@H, @Inst, FdTellHostId, @Args[0], 2, Res);
  Check('fd_tell '#$C4#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF#$C7#$CF' '#$C4#$C5#$D3#$CB#$D2#$C9#$D0#$D4#$CF#$D2#$C1': EBADF',
    (Trap = wtNone) and (Res = 8));

  WasiFilesCloseAll(H.Files);
  DeleteFile(FileName);
  RemoveDir(Root);
end;

begin
  if (ParamCount < 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('vy_wasi_selftest --selftest');
    Halt(2);
  end;

  { _start: fd_write(1, iov@0, 1, &nw@20); drop; proc_exit(3). iov -> "hi\n"@8 }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 13 01 11 00 41 01 41 00 41 01 41 14 10 00 1A 41 03 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('hello: '#$DA#$C1#$D0#$D5#$D3#$CB' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '');
  Check('hello: stdout "hi\n"', H.Out = 'hi' + #10);
  Check('hello: stderr '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', H.Err = '');
  Check('hello: proc_exit(3) '#$C4#$C1#$A4' '#$CB#$CF#$C4' 3', H.Exited and (H.ExitCode = 3));

  { fd 5 не ╕сну╓: fd_write поверта╓ ErrBadF=8, модуль виходить з цим кодом }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 10 01 0E 00 41 05 41 00 41 01 41 14 10 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('fd 5: '#$D7#$C9#$D7#$A6#$C4' '#$CE#$C5' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1', '#$CB#$CF#$C4' '#$D7#$C9#$C8#$CF#$C4#$D5' 8 (EBADF)', (Err = '') and (H.Out = '') and (H.ExitCode = 8));

  { fd 2 ╕де в stderr }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 13 01 11 00 41 02 41 00 41 01 41 14 10 00 1A 41 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('fd 2: '#$D7#$C9#$D7#$A6#$C4' '#$D5' stderr, '#$CE#$C5' '#$D7' stdout', (Err = '') and (H.Err = 'hi' + #10) and (H.Out = ''));

  { iovec за межею пам'ят╕: EFAULT=21 }
  Good := Hx(Head + Types + Imports + Rest +
    '0A 12 01 10 00 41 01 41 FF FF 03 41 01 41 14 10 00 10 01 0B ' + Data);
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('iovec '#$D0#$CF#$DA#$C1' '#$D0#$C1#$CD''''#$D1#$D4#$D4#$C0': EFAULT, '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'', (Err = '') and (H.Out = '') and (H.ExitCode = 21));

  { ╕мпорт поза allowlist (path_open) не вида╓ться }
  Good := Hx(Head + '01 04 01 60 00 00 02 24 01 16 ' + Wasi + '09 70 61 74 68 5F 6F 70 65 6E 00 00 ' +
    '03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 01 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('path_open '#$CE#$C5' '#$D7' allowlist: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'', Pos('path_open', Err) > 0);

  { чужий модуль ╕мпорт╕в теж не отриму╓ }
  Good := Hx(Head + '01 04 01 60 00 00 02 0B 01 03 65 6E 76 03 66 6F 6F 00 00 ' +
    '03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 01 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('env.foo '#$CE#$C5' '#$D7#$C9#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', Pos('env.foo', Err) > 0);

  { без _start }
  Good := Hx(Head + '01 04 01 60 00 00 03 02 01 00 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check(#$C2#$C5#$DA' _start: '#$DA#$D2#$CF#$DA#$D5#$CD#$A6#$CC#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', Pos('_start', Err) > 0);

  { паливо зупиня╓ неск╕нченний цикл ╕ тут }
  Good := Hx(Head + '01 04 01 60 00 00 03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 00 ' +
    '0A 09 01 07 00 03 40 0C 00 0B 0B');
  Err := WasiRun(Good, [], 5000, Inst, H);
  Check(#$CE#$C5#$D3#$CB#$A6#$CE#$DE#$C5#$CE#$CE#$C9#$CA' _start '#$DA#$D5#$D0#$C9#$CE#$D1#$A4' '#$D0#$C1#$CC#$C9#$D7#$CF'', Pos(#$D0#$C1#$CC#$C9#$D7#$CF'', Err) > 0);

  TestFdSeekAbi;
  TestFdFdstatAbi;

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASI_SELFTEST_OK');
end.
