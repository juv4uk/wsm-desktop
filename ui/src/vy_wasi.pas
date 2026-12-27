{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasi: хост WASI Preview 1 для рушія vy_wasm (ADR 0016, ADR 0032, етап K4).

  Базові імпорти wasi_snapshot_preview1: args_sizes_get, args_get,
  fd_read (fd 0 = stdin), fd_write (fd 1 = stdout, 2 = stderr),
  fd_fdstat_get і proc_exit. Ще шість викликів - environ_sizes_get,
  environ_get, clock_time_get, fd_prestat_get, fd_prestat_dir_name і
  fd_filestat_set_size - розв'язуються лише тому, що їх імпортує RTL під
  зовнішнім wasm-ld; нічого не видають: середовище порожнє, час - стала 0,
  preopen і обрізання розміру - ErrBadF. Якщо хост явно видав
  теку через WasiHostGrantDir, додаються path_open, fd_seek, fd_tell і fd_close -
  лише для файлів у цій теці. fd_fdstat_get описує stdin/stdout/stderr та відкриті
  файлові дескриптори, але не відкриває нових шляхів. Мережа, годинник
  і випадковість не видаються.
  Вивід збирається в буфери (з лімітом), а не пишеться кудись: куди його
  показати, вирішує Вишня.

  Без SysUtils і винятків, як і vy_wasm.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasi;

interface

uses
  vy_card, vy_wasm_types, vy_wasm_load, vy_wasm_exec, vy_wasm,
  wsm_wasi_sandbox, wsm_wasi_files;

const
  WasiOutCap = 1048576;          { ліміт збору виводу на потік: 1 МіБ }

type
  TWasiHost = record
    Args: array of string;
    Out, Err: AnsiString;
    StdinBytes: RawByteString;
    StdinPos: LongInt;
    ExitCode: LongInt;
    Exited: Boolean;
    { Файли чужої програми: лише в межах теки, виданої карткою.
      Порожній Root = preopen не видано, і тоді файлів немає взагалі. }
    Files: TWasiFiles;
    { Картка пакета, яка вирішує, що програмі дозволено. Без картки
      дозволено лише те, що не виходить за межі процесу. }
    Card: TCard;
    HasCard: Boolean;
    Refusal: string;
  end;

{ Видає програмі рівно те, що дозволила картка пакета (#2834).

  files=own-folder - тека пакета стає preopen;
  files=ask        - без згоди людини теки немає: хост не вміє питати, тож
                     відмовляє й каже чому;
  files=none або картки немає - файлів немає взагалі.

  True означає, що теку видано. Refusal заповнюється завжди, коли ні. }
function WasiHostApplyCard(var H: TWasiHost; const Card: TCard;
  const PackageDir: string): Boolean;

{ Чи дозволяє картка право R. Без картки - ні: мовчазна згода тут була б
  дірою, а не зручністю. }
function WasiHostAllows(const H: TWasiHost; R: TCardRight): Boolean;

{ Видає чужій програмі теку (preopen). False - якщо це не тека:
  мовчки видати корінь, якого немає, означало б відкрити шлях до
  помилки, яку потім шукати в іншому місці. }
function WasiHostGrantDir(var H: TWasiHost; const Dir: string): Boolean;

{ Резолвер і виклик для WasmInstantiate; Ctx = @TWasiHost. }
function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
function WasiStdinRead(var H: TWasiHost; Count: LongInt;
  var Data: RawByteString): LongInt;

function WasiCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; var Res: QWord): TWasmTrap;

{ Завантажує, створює екземпляр і виконує _start. '' = дійшло до кінця або proc_exit;
  інакше текст причини (завантаження, імпорт не видано, trap). Код виходу в H.ExitCode. }
function WasiRun(const Bytes: AnsiString; const Args: array of string; Fuel: Int64;
  var Inst: TWasmInst; var H: TWasiHost): string;

implementation

uses
  SysUtils;

function WasiHostAllows(const H: TWasiHost; R: TCardRight): Boolean;
begin
  WasiHostAllows := H.HasCard and (H.Card.Rights[R] <> 'none') and
    (H.Card.Rights[R] <> '');
end;

function WasiHostApplyCard(var H: TWasiHost; const Card: TCard;
  const PackageDir: string): Boolean;
var
  Right: string;
begin
  WasiHostApplyCard := False;
  H.Card := Card;
  H.HasCard := True;
  H.Refusal := '';

  Right := Card.Rights[crFiles];
  if Right = 'own-folder' then
  begin
    if WasiHostGrantDir(H, PackageDir) then
    begin
      WasiHostApplyCard := True;
      Exit;
    end;
    H.Refusal := 'files=missing-dir тека пакета недоступна';
    Exit;
  end;
  if Right = 'ask' then
  begin
    H.Refusal := 'files=ask потрібна згода людини, хост її не дає';
    Exit;
  end;
  H.Refusal := 'files=none картка не дозволяє files';
end;

function WasiHostGrantDir(var H: TWasiHost; const Dir: string): Boolean;
begin
  WasiHostGrantDir := DirectoryExists(Dir);
  if WasiHostGrantDir then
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
  IdEnvironSizes = 11;
  IdEnvironGet = 12;
  IdClockTimeGet = 13;
  IdFdPrestatGet = 14;
  IdFdPrestatDirName = 15;
  IdFdFilestatSetSize = 16;
  ErrAcces = 2;
  ErrBadF = 8;
  ErrFault = 21;
  ErrNoSpc = 28;

function WasiStdinRead(var H: TWasiHost; Count: LongInt;
  var Data: RawByteString): LongInt;
var
  Remaining: LongInt;
begin
  Data := '';
  if Count <= 0 then
  begin
    WasiStdinRead := 0;
    Exit;
  end;
  if (H.StdinPos < 0) or (H.StdinPos > Length(H.StdinBytes)) then
  begin
    WasiStdinRead := -ErrBadF;
    Exit;
  end;
  Remaining := Length(H.StdinBytes) - H.StdinPos;
  if Count > Remaining then
    Count := Remaining;
  if Count <= 0 then
  begin
    WasiStdinRead := 0;
    Exit;
  end;
  Data := Copy(H.StdinBytes, H.StdinPos + 1, Count);
  Inc(H.StdinPos, Count);
  WasiStdinRead := Length(Data);
end;

function WasiResolve(Ctx: Pointer; const ModName, Name: string): LongInt;
begin
  WasiResolve := -1;
  if ModName <> 'wasi_snapshot_preview1' then
    Exit;
  if Name = 'args_sizes_get' then
    WasiResolve := IdArgsSizes
  else if Name = 'args_get' then
    WasiResolve := IdArgsGet
  else if Name = 'fd_write' then
    WasiResolve := IdFdWrite
  else if Name = 'proc_exit' then
    WasiResolve := IdProcExit
  else if Name = 'fd_read' then
    WasiResolve := IdFdRead
  { Файлові виклики видаються ЛИШЕ коли картка дала теку. Без preopen
    path_open і далі не резолвиться - це та сама межа, що й раніше,
    просто тепер вона залежить від картки, а не від жорсткого списку. }
  { Недостатньо перевірити, що Root не порожній: локальний record у
    FPC не обнуляється, тож у неініціалізованому хості там може бути
    сміття - і файлові виклики резолвились би з безглуздим коренем.
    Тому вимагаємо, щоб Root був справжньою текою. }
  else if Name = 'fd_fdstat_get' then
    WasiResolve := IdFdFdstatGet
  { Ці шість викликів FPC-івський RTL імпортує, коли модуль зібрано
    зовнішнім wasm-ld: внутрішній лінкер вирізав ці шматки разом з
    імпортами, а wasm-ld тягне їх цілком. Розв'язуємо їх, але нічого не
    видаємо: середовище порожнє, годинник - стала 0, preopen і обрізання
    розміру - ErrBadF. Так модуль запускається, а межа пісочниці не
    рухається. }
  else if Name = 'environ_sizes_get' then
    WasiResolve := IdEnvironSizes
  else if Name = 'environ_get' then
    WasiResolve := IdEnvironGet
  else if Name = 'clock_time_get' then
    WasiResolve := IdClockTimeGet
  else if Name = 'fd_prestat_get' then
    WasiResolve := IdFdPrestatGet
  else if Name = 'fd_prestat_dir_name' then
    WasiResolve := IdFdPrestatDirName
  else if Name = 'fd_filestat_set_size' then
    WasiResolve := IdFdFilestatSetSize
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_tell') then
    WasiResolve := IdFdTell
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'path_open') then
    WasiResolve := IdPathOpen
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_close') then
    WasiResolve := IdFdClose
  else if (Ctx <> nil) and WasiFilesHasRoot(PHost(Ctx)^.Files) and (Name = 'fd_seek') then
    WasiResolve := IdFdSeek;
end;

function Le32(V: LongWord): AnsiString;
begin
  Le32 := Char(V and $FF) + Char((V shr 8) and $FF) + Char((V shr 16) and $FF) +
    Char((V shr 24) and $FF);
end;

function RdLe32(const S: AnsiString): LongWord;
begin
  RdLe32 := LongWord(Byte(S[1])) or (LongWord(Byte(S[2])) shl 8) or
    (LongWord(Byte(S[3])) shl 16) or (LongWord(Byte(S[4])) shl 24);
end;

function Le64(V: QWord): AnsiString;
begin
  Le64 := Le32(LongWord(V)) + Le32(LongWord(V shr 32));
end;

function WasiCall(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
  NArgs: LongInt; var Res: QWord): TWasmTrap;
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
  WasiCall := wtNone;
  H := PHost(Ctx);
  I := PWasmInst(Inst);
  SetLength(A, NArgs);
  for K := 0 to NArgs - 1 do
    A[K] := PQWord(Args + K)^;
  case HostId of
    IdProcExit:
      begin
        if NArgs <> 1 then
        begin
          WasiCall := wtHost;
          Exit;
        end;
        H^.ExitCode := LongInt(A[0]);
        H^.Exited := True;
        WasiCall := wtHost;
      end;
    IdArgsSizes:
      begin
        if NArgs <> 2 then
        begin
          WasiCall := wtHost;
          Exit;
        end;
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
        begin
          WasiCall := wtHost;
          Exit;
        end;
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
        if NArgs <> 9 then begin WasiCall := wtHost; Exit; end;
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
        if NArgs <> 4 then begin WasiCall := wtHost; Exit; end;
        if A[2] > 1024 then
        begin Res := ErrFault; Exit; end;
        Total := 0;
        for J := 0 to LongInt(A[2]) - 1 do
        begin
          if not WasmMemRead(I^, LongInt(A[1]) + J * 8, 8, Raw) then
          begin Res := ErrFault; Exit; end;
          IovPtr := RdLe32(Raw);
          IovLen := RdLe32(Copy(Raw, 5, 4));
          if IovLen = 0 then Continue;
          if A[0] = 0 then
            K := WasiStdinRead(H^, LongInt(IovLen), FileData)
          else if A[0] > QWord(High(LongInt)) then
            K := -ErrBadF
          else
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
        if NArgs <> 1 then begin WasiCall := wtHost; Exit; end;
        K := WasiFileClose(H^.Files, LongInt(A[0]));
        if K < 0 then Res := LongWord(-K) else Res := 0;
      end;
    IdFdSeek:
      begin
        if NArgs <> 4 then begin WasiCall := wtHost; Exit; end;
        { Preview 1: offset - це i64 за значенням, а newoffset - адреса
          восьми байтів у пам'яті гостя. Перевіряємо адресу до зміни
          позиції, щоб хибний вказівник не мав побічного ефекту. }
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
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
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
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
        if A[0] > QWord(High(LongInt)) then
        begin Res := ErrBadF; Exit; end;
        if A[0] = 0 then
          Data := Char(2) + StringOfChar(#0, 7) + Le64(2) + Le64(0)
        else if (A[0] = 1) or (A[0] = 2) then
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
    IdEnvironSizes:
      begin
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
        if WasmMemWrite(I^, LongInt(A[0]), Le32(0)) and
           WasmMemWrite(I^, LongInt(A[1]), Le32(0)) then
          Res := 0
        else
          Res := ErrFault;
      end;
    IdEnvironGet:
      begin
        { Змінних середовища немає, тож писати в пам'ять гостя нічого. }
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
        Res := 0;
      end;
    IdClockTimeGet:
      begin
        { Годинник видається лише тоді, коли картка пакета написала clock=read
          (#2834). Без права - ErrAcces, а не нуль: нуль виглядав як справжній
          час і приховував, що права немає. Справжнього джерела часу в хості ще
          немає, тому з правом лишається стала 0 - і це окрема робота, а не
          мовчазна підміна. }
        if NArgs <> 3 then begin WasiCall := wtHost; Exit; end;
        if not WasiHostAllows(H^, crClock) then
          Res := ErrAcces
        else if WasmMemWrite(I^, LongInt(A[2]), Le64(0)) then
          Res := 0
        else
          Res := ErrFault;
      end;
    IdFdPrestatGet:
      begin
        { preopen не видано: кожен fd понад 2 - не тека. }
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
        Res := ErrBadF;
      end;
    IdFdPrestatDirName:
      begin
        if NArgs <> 3 then begin WasiCall := wtHost; Exit; end;
        Res := ErrBadF;
      end;
    IdFdFilestatSetSize:
      begin
        { Розмір не обрізаємо: файлів не видано, а потоки розміру не мають. }
        if NArgs <> 2 then begin WasiCall := wtHost; Exit; end;
        Res := ErrBadF;
      end;
    IdFdWrite:
      begin
        if NArgs <> 4 then
        begin
          WasiCall := wtHost;
          Exit;
        end;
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
    WasiCall := wtHost;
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
  H.StdinPos := 0;
  WasiRun := WasmLoad(Bytes, M);
  if WasiRun <> '' then
    Exit;
  WasiRun := WasmInstantiate(M, Inst, @WasiResolve, @WasiCall, @H, Fuel, 0);
  if WasiRun <> '' then
  begin
    if H.Exited then
      WasiRun := '';
    Exit;
  end;
  Fn := WasmFindExport(M, '_start');
  if Fn < 0 then
  begin
    WasiRun := 'немає експорту _start';
    Exit;
  end;
  T := WasmInvoke(Inst, Fn, [], R, Has);
  if H.Exited then
    WasiRun := ''
  else if T <> wtNone then
    WasiRun := WasmTrapText(T)
  else
    WasiRun := '';
end;

end.
