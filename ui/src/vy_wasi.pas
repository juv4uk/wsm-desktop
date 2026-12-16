{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_wasi: хост WASI Preview 1 для рушія vy_wasm (ADR 0016, ADR 0032, етап K4).

  Реально доступні операції: args_sizes_get, args_get, fd_write (fd 1 = stdout,
  2 = stderr), proc_exit. FPC 3.3.1 WASI RTL статично імпортує частину Preview 1 API
  навіть тоді, коли програма їх не викликає. Тому відомі, але заборонені виклики
  (файли, каталог, мережа, clock, random, environment) зв'язуються лише з безпечною
  заглушкою, яка повертає ENOTCAPABLE і не торкається пам'яті/ОС. Невідомий імпорт
  усе одно відхиляє екземпляр. Вивід збирається в обмежені буфери; куди його показати,
  вирішує Вишня.

  Без SysUtils і винятків, як і vy_wasm.
}
{$mode objfpc}{$H+}
{$Q-}{$R-}
unit vy_wasi;

interface

uses
  vy_wasm;

const
  WasiOutCap = 1048576;          { ліміт збору виводу на потік: 1 МіБ }
  WasiErrNotCapable = 76;        { WASI Preview 1 ENOTCAPABLE }

type
  TWasiHost = record
    Args: array of string;
    Out, Err: AnsiString;
    ExitCode: LongInt;
    Exited: Boolean;
  end;

{ Резолвер і виклик для WasmInstantiate; Ctx = @TWasiHost. }
function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
function WasiCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; out Res: QWord): TWasmTrap;

{ Завантажує, створює екземпляр і виконує _start. Args це повний WASI argv, включно з argv[0]
  (ім'я програми); FPC ParamCount рахує лише наступні аргументи. '' = дійшло до кінця або proc_exit;
  інакше текст причини (завантаження, імпорт не видано, trap). Код виходу в H.ExitCode. }
function WasiRun(const Bytes: AnsiString; const Args: array of string; Fuel: Int64;
  var Inst: TWasmInst; var H: TWasiHost): string;

implementation

const
  IdArgsSizes = 1;
  IdArgsGet = 2;
  IdFdWrite = 3;
  IdProcExit = 4;
  IdDenied = 5;
  ErrBadF = 8;
  ErrFault = 21;
  ErrNoSpc = 28;
  DeniedImports: array[0..22] of string = (
    'clock_time_get',
    'environ_get',
    'environ_sizes_get',
    'fd_close',
    'fd_fdstat_get',
    'fd_filestat_get',
    'fd_filestat_set_size',
    'fd_filestat_set_times',
    'fd_prestat_dir_name',
    'fd_prestat_get',
    'fd_read',
    'fd_readdir',
    'fd_seek',
    'fd_tell',
    'path_create_directory',
    'path_filestat_get',
    'path_open',
    'path_readlink',
    'path_remove_directory',
    'path_rename',
    'path_unlink_file',
    'poll_oneoff',
    'random_get'
  );

function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
var
  K: LongInt;
begin
  Result := -1;
  if ModName <> 'wasi_snapshot_preview1' then
    Exit;
  if Name = 'args_sizes_get' then
    Result := IdArgsSizes
  else if Name = 'args_get' then
    Result := IdArgsGet
  else if Name = 'fd_write' then
    Result := IdFdWrite
  else if Name = 'proc_exit' then
    Result := IdProcExit
  else
    for K := Low(DeniedImports) to High(DeniedImports) do
      if Name = DeniedImports[K] then
        Exit(IdDenied);
end;

function Le32(V: LongWord): AnsiString;
begin
  Result := Char(V and $FF) + Char((V shr 8) and $FF) + Char((V shr 16) and $FF) +
    Char((V shr 24) and $FF);
end;

function RdLe32(const S: AnsiString): LongWord;
begin
  Result := LongWord(Byte(S[1])) or (LongWord(Byte(S[2])) shl 8) or
    (LongWord(Byte(S[3])) shl 16) or (LongWord(Byte(S[4])) shl 24);
end;

function WasiCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; out Res: QWord): TWasmTrap;
type
  PHost = ^TWasiHost;
var
  H: PHost;
  I: PWasmInst;
  A: array of QWord;
  K, J: LongInt;
  IovPtr, IovLen, Total: LongWord;
  Raw, Data: AnsiString;
  Cnt, Sz: LongWord;
  P, Q: LongWord;
begin
  Res := 0;
  Result := wtNone;
  { Стандартний FPC RTL посилається на ці функції, але система не дає їм прав. }
  if HostId = IdDenied then
  begin
    Res := WasiErrNotCapable;
    Exit(wtNone);
  end;
  H := PHost(Ctx);
  I := PWasmInst(Inst);
  SetLength(A, NArgs);
  for K := 0 to NArgs - 1 do
    A[K] := PQWord(Args + K)^;
  case HostId of
    IdProcExit:
      begin
        if NArgs <> 1 then
          Exit(wtHost);
        H^.ExitCode := LongInt(A[0]);
        H^.Exited := True;
        Result := wtHost;
      end;
    IdArgsSizes:
      begin
        if NArgs <> 2 then
          Exit(wtHost);
        Cnt := Length(H^.Args);
        Sz := 0;
        for K := 0 to High(H^.Args) do
          Sz := Sz + LongWord(Length(H^.Args[K])) + 1;
        if WasmMemWrite(I^, LongInt(A[0]), Le32(Cnt)) and
           WasmMemWrite(I^, LongInt(A[1]), Le32(Sz)) then
          Res := 0
        else
          Res := ErrFault;
      end;
    IdArgsGet:
      begin
        if NArgs <> 2 then
          Exit(wtHost);
        P := A[0];
        Q := A[1];
        Res := 0;
        for K := 0 to High(H^.Args) do
        begin
          if not (WasmMemWrite(I^, LongInt(P), Le32(Q)) and
             WasmMemWrite(I^, LongInt(Q), H^.Args[K] + #0)) then
          begin
            Res := ErrFault;
            Break;
          end;
          Inc(P, 4);
          Inc(Q, LongWord(Length(H^.Args[K])) + 1);
        end;
      end;
    IdFdWrite:
      begin
        if NArgs <> 4 then
          Exit(wtHost);
        if (A[0] <> 1) and (A[0] <> 2) then
        begin
          Res := ErrBadF;
          Exit;
        end;
        if A[2] > 1024 then
        begin
          Res := ErrFault;
          Exit;
        end;
        Total := 0;
        for J := 0 to LongInt(A[2]) - 1 do
        begin
          if not WasmMemRead(I^, LongInt(A[1]) + J * 8, 8, Raw) then
          begin
            Res := ErrFault;
            Exit;
          end;
          IovPtr := RdLe32(Copy(Raw, 1, 4));
          IovLen := RdLe32(Copy(Raw, 5, 4));
          if (IovLen > WasiOutCap) or not WasmMemRead(I^, LongInt(IovPtr), LongInt(IovLen), Data) then
          begin
            Res := ErrFault;
            Exit;
          end;
          if A[0] = 1 then
          begin
            if Length(H^.Out) + Length(Data) > WasiOutCap then
            begin
              Res := ErrNoSpc;
              Exit;
            end;
            H^.Out := H^.Out + Data;
          end
          else
          begin
            if Length(H^.Err) + Length(Data) > WasiOutCap then
            begin
              Res := ErrNoSpc;
              Exit;
            end;
            H^.Err := H^.Err + Data;
          end;
          Total := Total + IovLen;
        end;
        if WasmMemWrite(I^, LongInt(A[3]), Le32(Total)) then
          Res := 0
        else
          Res := ErrFault;
      end;
  else
    Result := wtHost;
  end;
end;

function WasiRun(const Bytes: AnsiString; const Args: array of string; Fuel: Int64;
  var Inst: TWasmInst; var H: TWasiHost): string;
var
  M: TWasmModule;
  Fn: LongInt;
  R: QWord;
  Has: Boolean;
  T: TWasmTrap;
  K: LongInt;
begin
  SetLength(H.Args, Length(Args));
  for K := 0 to High(Args) do
    H.Args[K] := Args[K];
  H.Out := '';
  H.Err := '';
  H.ExitCode := 0;
  H.Exited := False;
  Result := WasmLoad(Bytes, M);
  if Result <> '' then
    Exit;
  Result := WasmInstantiate(M, Inst, @WasiResolve, @WasiCall, @H, Fuel, 0);
  if Result <> '' then
  begin
    if H.Exited then
      Result := '';
    Exit;
  end;
  Fn := WasmFindExport(M, '_start');
  if Fn < 0 then
    Exit('немає експорту _start');
  T := WasmInvoke(Inst, Fn, [], R, Has);
  if H.Exited then
    Result := ''
  else if T <> wtNone then
    Result := WasmTrapText(T)
  else
    Result := '';
end;

end.
