{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест: FPC clock.wasm виконується саме в нашому vy_wasm/vy_wasi, не лише у Wasmtime. }
{$mode objfpc}{$H+}
program vy_hodynnyk_wasm_selftest;

uses
  Classes, SysUtils, vy_wasm, vy_wasi;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

function LoadModule(const Path: string; out Bytes: AnsiString): Boolean;
var
  F: TFileStream;
begin
  Bytes := '';
  Result := False;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if (F.Size < 8) or (F.Size > 1048576) then
        Exit;
      SetLength(Bytes, F.Size);
      F.ReadBuffer(Bytes[1], Length(Bytes));
      Result := True;
    finally
      F.Free;
    end;
  except
    Bytes := '';
    Result := False;
  end;
end;

var
  Bytes: AnsiString;
  Inst: TWasmInst;
  Host: TWasiHost;
  Err, ClockText: string;
begin
  if ParamCount <> 2 then
  begin
    WriteLn('vy_hodynnyk_wasm_selftest <clock.wasm> <HH:MM:SS>');
    Halt(2);
  end;

  ClockText := ParamStr(2);
  Checks := 0;
  Failures := 0;
  Check('WASM-файл читається повністю', LoadModule(ParamStr(1), Bytes));
  if Bytes = '' then
    Halt(1);

  FillChar(Inst, SizeOf(Inst), 0);
  Err := WasiRun(Bytes, ['clock.wasm', ClockText], 2000000, Inst, Host);
  if Err <> '' then
    WriteLn('  WASI trap: ', Err);
  WriteLn('  WASI result: exit=', Host.ExitCode, ', exited=', Host.Exited,
    ', stdout bytes=', Length(Host.Out), ', stderr bytes=', Length(Host.Err));
  Check('наш FPC WASM-рушій створює екземпляр і виконує _start', Err = '');
  Check('argv[0] містить ім''я модуля', (Length(Host.Args) = 2) and
    (Host.Args[0] = 'clock.wasm'));
  Check('clock.read приходить як argv[1]', (Length(Host.Args) = 2) and
    (Host.Args[1] = ClockText));
  Check('віконний stdout містить переданий час', Host.Out = ClockText + #10);
  Check('stdout без stderr', Host.Err = '');
  Check('успішне завершення з кодом 0', Host.Exited and (Host.ExitCode = 0));

  FillChar(Inst, SizeOf(Inst), 0);
  Err := WasiRun(Bytes, ['clock.wasm', '24:00:00'], 2000000, Inst, Host);
  if Err <> '' then
    WriteLn('  invalid-time WASI trap: ', Err);
  Check('невалідний час повертає код 3', (Err = '') and Host.Exited and
    (Host.ExitCode = 3));
  Check('невалідний час не пише stdout', Host.Out = '');

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('HODYNKNYK_WASM_SELFTEST_OK');
end.
