{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест хоста WASI P1 (vy_wasi) на модулях, зібраних вручну в байтах. }
{$mode objfpc}{$H+}
program vy_wasi_selftest;

uses
  vy_wasm, vy_wasi;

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
  HostId: LongInt;
  DeniedResult: QWord;
  DeniedTrap: TWasmTrap;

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

  { FPC RTL імпортує частину файлового API навіть для програми без роботи з файлами.
    Резолвер дає лише заглушку: вона повертає ENOTCAPABLE і не торкається ОС. }
  HostId := WasiResolve(nil, 'wasi_snapshot_preview1', 'path_open');
  Check('path_open відомий лише як deny-stub', HostId >= 0);
  DeniedResult := 0;
  DeniedTrap := WasiCall(nil, nil, HostId, nil, 0, DeniedResult);
  Check('deny-stub повертає ENOTCAPABLE без доступу до пам’яті', (DeniedTrap = wtNone) and
    (DeniedResult = WasiErrNotCapable));

  Good := Hx(Head + '01 04 01 60 00 00 02 24 01 16 ' + Wasi + '09 70 61 74 68 5F 6F 70 65 6E 00 00 ' +
    '03 02 01 00 07 0A 01 06 5F 73 74 61 72 74 00 01 0A 04 01 02 00 0B');
  Err := WasiRun(Good, [], 10000, Inst, H);
  Check('модуль із невикористаним path_open може стартувати без доступу до файлів', Err = '');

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

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_WASI_SELFTEST_OK');
end.
