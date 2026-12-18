{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Доч╕рн╕й процес програми з поверхнею (наприклад IDE fp, ADR 0012, #948). Оболонка
  запуска╓ його, да╓ два канали (труби) ╕ розмовля╓ з ним рядками протоколу vy_proto.
  Канали передаються номерами дескриптор╕в у зм╕нних VYSHNIA_IN (оболонка -> програма)
  ╕ VYSHNIA_OUT (програма -> оболонка); стандартн╕ потоки програми йдуть у /dev/null,
  щоб ╖╖ шапки й помилки не псували екран. Лише Linux; де╕нде запуск поверта╓ помилку.
}
unit vy_proc;

{$mode objfpc}{$H+}

interface

type
  TProc = record
    Pid: LongInt;          { 0: не запущено }
    RFd, WFd: LongInt;     { читання в╕д програми, запис до не╖ }
    Buf: string;           { недочитаний рядок }
    Alive: Boolean;
  end;

{ Запуска╓ Path з с╕ткою Cols x Rows; поверта╓ порожн╕й рядок або текст помилки. }
function ProcStart(var P: TProc; const Path: string; Cols, Rows: LongInt): string;
{ Наступний повний рядок в╕д програми, якщо в╕н уже прийшов (без оч╕кування). }
function ProcLine(var P: TProc; out Line: string): Boolean;
{ Надсила╓ рядок (к╕нець рядка дода╓ться). }
procedure ProcSend(var P: TProc; const Line: string);
{ Чи ще працю╓ програма (п╕сля завершення Alive = False). }
procedure ProcPoll(var P: TProc);
{ Просить завершитись ╕, якщо не вийшла, забира╓ силою; закрива╓ канали. }
procedure ProcStop(var P: TProc);

implementation

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils;

function ProcStart(var P: TProc; const Path: string; Cols, Rows: LongInt): string;
var
  A, B: TFilDes;
  Pid, I, Z: LongInt;
  Args: array[0..1] of PChar;
  Env: array of PChar;
  Extra: array[0..3] of string;
  E: PPChar;
  N: LongInt;
  NullFd: LongInt;
begin
  P.Pid := 0;
  P.Alive := False;
  P.Buf := '';
  if not FileExists(Path) then
    Exit(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF': ' + Path);
  if fpPipe(A) <> 0 then
    Exit(#$D4#$D2#$D5#$C2#$C1' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C1'');
  if fpPipe(B) <> 0 then
  begin
    fpClose(A[0]); fpClose(A[1]);
    Exit(#$D4#$D2#$D5#$C2#$C1' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C1'');
  end;
  { A: програма -> оболонка, B: оболонка -> програма }
  Extra[0] := 'VYSHNIA_IN=' + IntToStr(B[0]);
  Extra[1] := 'VYSHNIA_OUT=' + IntToStr(A[1]);
  Extra[2] := 'VYSHNIA_COLS=' + IntToStr(Cols);
  Extra[3] := 'VYSHNIA_ROWS=' + IntToStr(Rows);
  N := 0;
  E := envp;
  while (E <> nil) and (E[N] <> nil) do
    Inc(N);
  SetLength(Env, N + 5);
  for I := 0 to N - 1 do
    Env[I] := E[I];
  for I := 0 to 3 do
    Env[N + I] := PChar(Extra[I]);
  Env[N + 4] := nil;
  Args[0] := PChar(Path);
  Args[1] := nil;
  fpSignal(SIGPIPE, SignalHandler(SIG_IGN));
  Pid := fpFork;
  if Pid < 0 then
  begin
    fpClose(A[0]); fpClose(A[1]); fpClose(B[0]); fpClose(B[1]);
    Exit('fork '#$CE#$C5' '#$D7#$C4#$C1#$D7#$D3#$D1'');
  end;
  if Pid = 0 then
  begin
    { дитина: стандартн╕ потоки в /dev/null, зайв╕ дескриптори закрито }
    NullFd := fpOpen('/dev/null', O_RDWR);
    if NullFd >= 0 then
    begin
      fpDup2(NullFd, 0);
      fpDup2(NullFd, 1);
      fpDup2(NullFd, 2);
    end;
    for Z := 3 to 255 do
      if (Z <> B[0]) and (Z <> A[1]) then
        fpClose(Z);
    fpExecve(Path, @Args[0], @Env[0]);
    fpExit(127);
  end;
  fpClose(B[0]);
  fpClose(A[1]);
  P.Pid := Pid;
  P.RFd := A[0];
  P.WFd := B[1];
  P.Alive := True;
  fpFcntl(P.RFd, F_SETFL, fpFcntl(P.RFd, F_GETFL) or O_NONBLOCK);
  Result := '';
end;

function ProcLine(var P: TProc; out Line: string): Boolean;
var
  Chunk: array[0..4095] of Char;
  N, K: LongInt;
  S: string;
begin
  Line := '';
  Result := False;
  if P.Pid = 0 then
    Exit;
  K := Pos(#10, P.Buf);
  if K = 0 then
  begin
    N := fpRead(P.RFd, @Chunk[0], SizeOf(Chunk));
    if N > 0 then
    begin
      SetString(S, PChar(@Chunk[0]), N);
      P.Buf := P.Buf + S;
      K := Pos(#10, P.Buf);
    end
    else if N = 0 then
      P.Alive := False;      { к╕нець труби: програма закрила канал }
  end;
  if K > 0 then
  begin
    Line := Copy(P.Buf, 1, K - 1);
    Delete(P.Buf, 1, K);
    Result := True;
  end;
end;

procedure ProcSend(var P: TProc; const Line: string);
var
  S: string;
begin
  if (P.Pid = 0) or not P.Alive then
    Exit;
  S := Line + #10;
  if fpWrite(P.WFd, PChar(S), Length(S)) < 0 then
    P.Alive := False;
end;

procedure ProcPoll(var P: TProc);
var
  St: cint;
begin
  if P.Pid = 0 then
    Exit;
  if fpWaitPid(P.Pid, St, WNOHANG) = P.Pid then
  begin
    P.Alive := False;
    P.Pid := -P.Pid;      { уже з╕брана: вбивати н╕чого }
  end;
end;

procedure ProcStop(var P: TProc);
var
  St: cint;
  I: LongInt;
begin
  if P.Pid = 0 then
    Exit;
  if P.Pid > 0 then
  begin
    for I := 1 to 20 do
    begin
      if fpWaitPid(P.Pid, St, WNOHANG) = P.Pid then
        Break;
      if I = 10 then
        fpKill(P.Pid, SIGTERM);
      if I = 18 then
        fpKill(P.Pid, SIGKILL);
      Sleep(50);
    end;
    fpWaitPid(P.Pid, St, WNOHANG);
  end;
  fpClose(P.RFd);
  fpClose(P.WFd);
  P.Pid := 0;
  P.Alive := False;
end;

{$ELSE}

function ProcStart(var P: TProc; const Path: string; Cols, Rows: LongInt): string;
begin
  P.Pid := 0;
  P.Alive := False;
  Result := #$DA#$C1#$D0#$D5#$D3#$CB' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD' '#$D0#$D2#$C1#$C3#$C0#$A4' '#$CC#$C9#$DB#$C5' '#$D7' Linux';
end;

function ProcLine(var P: TProc; out Line: string): Boolean;
begin
  Line := '';
  Result := False;
end;

procedure ProcSend(var P: TProc; const Line: string);
begin
end;

procedure ProcPoll(var P: TProc);
begin
end;

procedure ProcStop(var P: TProc);
begin
  P.Pid := 0;
end;

{$ENDIF}

end.
