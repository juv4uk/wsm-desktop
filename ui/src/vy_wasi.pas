{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_wasi: хост WASI Preview 1 для руш╕я vy_wasm (ADR 0016, ADR 0032, етап K4).

  Базов╕ ╕мпорти wasi_snapshot_preview1: args_sizes_get, args_get, fd_write
  (fd 1 = stdout, 2 = stderr), proc_exit. Якщо хост явно видав теку через
  WasiHostGrantDir, додаються path_open, fd_read, fd_seek, fd_tell ╕ fd_close -
  лише для файл╕в у ц╕й тец╕. fd_fdstat_get опису╓ stdout/stderr та в╕дкрит╕
  файлов╕ дескриптори, але не в╕дкрива╓ нових шлях╕в. Мережа, годинник
  ╕ випадков╕сть не видаються.
  Вив╕д збира╓ться в буфери (з л╕м╕том), а не пишеться кудись: куди його
  показати, вир╕шу╓ Вишня.

  Без SysUtils ╕ винятк╕в, як ╕ vy_wasm.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
{$Q-}{$R-}
unit vy_wasi;

interface

uses
  vy_wasm, wsm_wasi_sandbox, wsm_wasi_files;

const
  WasiOutCap = 1048576;          { л╕м╕т збору виводу на пот╕к: 1 М╕Б }

type
  TWasiHost = record
    Args: array of string;
    Out, Err: AnsiString;
    ExitCode: LongInt;
    Exited: Boolean;
    { Файли чужо╖ програми: лише в межах теки, видано╖ карткою.
      Порожн╕й Root = preopen не видано, ╕ тод╕ файл╕в нема╓ взагал╕. }
    Files: TWasiFiles;
  end;

{ Вида╓ чуж╕й програм╕ теку (preopen). False - якщо це не тека:
  мовчки видати кор╕нь, якого нема╓, означало б в╕дкрити шлях до
  помилки, яку пот╕м шукати в ╕ншому м╕сц╕. }
function WasiHostGrantDir(var H: TWasiHost; const Dir: string): Boolean;

{ Резолвер ╕ виклик для WasmInstantiate; Ctx = @TWasiHost. }
function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
function WasiCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; out Res: QWord): TWasmTrap;

{ Завантажу╓, створю╓ екземпляр ╕ викону╓ _start. '' = д╕йшло до к╕нця або proc_exit;
  ╕накше текст причини (завантаження, ╕мпорт не видано, trap). Код виходу в H.ExitCode. }
function WasiRun(const Bytes: AnsiString; const Args: array of string; Fuel: Int64;
  var Inst: TWasmInst; var H: TWasiHost): string;

implementation

uses
  SysUtils;

function WasiHostGrantDir(var H: TWasiHost; const Dir: string): Boolean;
begin
  Result := DirectoryExists(Dir);
  if Result then
    WasiFilesInit(H.Files, Dir);
end;

type
  PHost = ^TWasiHost;

const
  IdArgsSizes = 1;
  IdArgsGet = 2;
  IdFdWrite = 3;
  IdProcExit = 4;
  IdPathOpen = 5;
  IdFdRead = 6;
  IdFdClose = 7;
  IdFdSeek = 8;
  IdFdFdstatGet = 9;
  IdFdTell = 10;
  ErrBadF = 8;
  ErrFault = 21;
  ErrNoSpc = 28;

function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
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
  { Файлов╕ виклики видаються ЛИШЕ коли картка дала теку. Без preopen
    path_open ╕ дал╕ не резолвиться - це та сама межа, що й ран╕ше,
    просто тепер вона залежить в╕д картки, а не в╕д жорсткого списку. }
  { Недостатньо перев╕рити, що Root не порожн╕й: локальний record у
    FPC не обнуля╓ться, тож у не╕н╕ц╕ал╕зованому хост╕ там може бути
    см╕ття - ╕ файлов╕ виклики резолвились би з безглуздим коренем.
    Тому вимага╓мо, щоб Root був справжньою текою. }
  else if Name = 'fd_fdstat_get' then
    Result := IdFdFdstatGet
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_tell') then
    Result := IdFdTell
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'path_open') then
    Result := IdPathOpen
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_read') then
    Result := IdFdRead
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_close') then
    Result := IdFdClose
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_seek') then
    Result := IdFdSeek;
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

function Le64(V: QWord): AnsiString;
begin
  Result := Le32(LongWord(V)) + Le32(LongWord(V shr 32));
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
  FileData: RawByteString;
  Cnt, Sz: LongWord;
  P, Q: LongWord;
  NewPosition: Int64;
begin
  Res := 0;
  Result := wtNone;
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
    IdPathOpen:
      begin
        if NArgs <> 9 then Exit(wtHost);
        if not WasmMemRead(I^, LongInt(A[2]), LongInt(A[3]), Raw) then
        begin Res := ErrFault; Exit; end;
        K := WasiFileOpen(H^.Files, Raw);
        if K < 0 then begin Res := LongWord(-K); Exit; end;
        if not WasmMemWrite(I^, LongInt(A[8]), Le32(LongWord(K))) then
        begin WasiFileClose(H^.Files, K); Res := ErrFault; Exit; end;
        Res := 0;
      end;
    IdFdRead:
      begin
        if NArgs <> 4 then Exit(wtHost);
        Total := 0;
        for J := 0 to LongInt(A[2]) - 1 do
        begin
          if not WasmMemRead(I^, LongInt(A[1]) + J * 8, 8, Raw) then
          begin Res := ErrFault; Exit; end;
          IovPtr := RdLe32(Raw);
          IovLen := RdLe32(Copy(Raw, 5, 4));
          if IovLen = 0 then Continue;
          K := WasiFileRead(H^.Files, LongInt(A[0]), LongInt(IovLen), FileData);
          if K < 0 then begin Res := LongWord(-K); Exit; end;
          if K = 0 then Break;
          if not WasmMemWrite(I^, LongInt(IovPtr), FileData) then
          begin Res := ErrFault; Exit; end;
          Inc(Total, LongWord(K));
          if LongWord(K) < IovLen then Break;
        end;
        if not WasmMemWrite(I^, LongInt(A[3]), Le32(Total)) then
        begin Res := ErrFault; Exit; end;
        Res := 0;
      end;
    IdFdClose:
      begin
        if NArgs <> 1 then Exit(wtHost);
        K := WasiFileClose(H^.Files, LongInt(A[0]));
        if K < 0 then Res := LongWord(-K) else Res := 0;
      end;
    IdFdSeek:
      begin
        if NArgs <> 4 then Exit(wtHost);
        { Preview 1: offset - це i64 за значенням, а newoffset - адреса
          восьми байт╕в у пам'ят╕ гостя. Перев╕ря╓мо адресу до зм╕ни
          позиц╕╖, щоб хибний вказ╕вник не мав поб╕чного ефекту. }
        if not WasmMemRead(I^, LongInt(A[3]), 8, Raw) then
        begin Res := ErrFault; Exit; end;
        K := WasiFileSeek(H^.Files, LongInt(A[0]), Int64(A[1]), LongInt(A[2]));
        if K < 0 then begin Res := LongWord(-K); Exit; end;
        K := WasiFilePosition(H^.Files, LongInt(A[0]), NewPosition);
        if K < 0 then begin Res := LongWord(-K); Exit; end;
        if not WasmMemWrite(I^, LongInt(A[3]), Le64(QWord(NewPosition))) then
          Res := ErrFault
        else
          Res := 0;
      end;
    IdFdTell:
      begin
        if NArgs <> 2 then Exit(wtHost);
        if A[0] > QWord(High(LongInt)) then
        begin Res := ErrBadF; Exit; end;
        if A[1] > QWord(High(LongInt)) then
        begin Res := ErrFault; Exit; end;
        K := WasiFilePosition(H^.Files, LongInt(A[0]), NewPosition);
        if K < 0 then
          Res := LongWord(-K)
        else if not WasmMemWrite(I^, LongInt(A[1]), Le64(QWord(NewPosition))) then
          Res := ErrFault
        else
          Res := 0;
      end;
    IdFdFdstatGet:
      begin
        if NArgs <> 2 then Exit(wtHost);
        if A[0] > QWord(High(LongInt)) then
        begin Res := ErrBadF; Exit; end;
        if (A[0] = 1) or (A[0] = 2) then
          Data := Char(2) + StringOfChar(#0, 7) + Le64(64) + Le64(0)
        else
        begin
          if not WasiFileIsOpen(H^.Files, LongInt(A[0])) then
          begin Res := ErrBadF; Exit; end;
          Data := Char(4) + StringOfChar(#0, 7) + Le64(38) + Le64(0);
        end;
        if A[1] > QWord(High(LongInt)) then
          Res := ErrFault
        else if not WasmMemWrite(I^, LongInt(A[1]), Data) then
          Res := ErrFault
        else
          Res := 0;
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
    Exit('нема╓ експорту _start');
  T := WasmInvoke(Inst, Fn, [], R, Has);
  if H.Exited then
    Result := ''
  else if T <> wtNone then
    Result := WasmTrapText(T)
  else
    Result := '';
end;

end.
