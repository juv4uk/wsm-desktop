{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_mcp_server_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, BaseUnix, Sockets, vy_mcp_host, vy_mcp_json, cwstring;

function ReadStdioLine(var Line: string): Boolean;
var
  C: Char;
  N: LongInt;
  TooLong: Boolean;
begin
  Line := '';
  TooLong := False;
  ReadStdioLine := False;
  while True do
  begin
    N := FileRead(StdInputHandle, C, 1);
    if N <= 0 then
      Exit(False);
    if C = #10 then
    begin
      if TooLong then
        Line := StringOfChar(' ', McpMaxMessageBytes + 1);
      Exit(True);
    end;
    if C <> #13 then
      if Length(Line) < McpMaxMessageBytes then
        Line := Line + C
      else
        TooLong := True;
  end;
end;

function ReadSocketLine(FD: LongInt; var Line: string): Boolean;
var
  C: Char;
  N: LongInt;
  TooLong: Boolean;
begin
  Line := '';
  TooLong := False;
  ReadSocketLine := False;
  while True do
  begin
    N := fpRecv(FD, @C, 1, 0);
    if N <= 0 then
      Exit(False);
    if C = #10 then
    begin
      if TooLong then
        Line := StringOfChar(' ', McpMaxMessageBytes + 1);
      Exit(True);
    end;
    if C <> #13 then
      if Length(Line) < McpMaxMessageBytes then
        Line := Line + C
      else
        TooLong := True;
  end;
end;

function SendSocketLine(FD: LongInt; const MessageText: string): Boolean;
var
  S: string;
  Offset, N: LongInt;
begin
  S := MessageText + #10;
  Offset := 0;
  SendSocketLine := False;
  while Offset < Length(S) do
  begin
    N := fpSend(FD, @S[Offset + 1], Length(S) - Offset, 0);
    if N <= 0 then
      Exit(False);
    Inc(Offset, N);
  end;
  SendSocketLine := True;
end;

procedure ServeStdio;
var
  Session: TMcpSession;
  Line, Reply: string;
begin
  McpSessionInit(Session);
  while ReadStdioLine(Line) do
  begin
    if Line = '' then
      Continue;
    Reply := McpHandle(Line, Session);
    if Reply <> '' then
    begin
      WriteLn(Output, Reply);
      Flush(Output);
    end;
  end;
end;

procedure ServeClient(FD: LongInt);
var
  Session: TMcpSession;
  Line, Reply: string;
begin
  McpSessionInit(Session);
  while ReadSocketLine(FD, Line) do
  begin
    if Line = '' then
      Continue;
    Reply := McpHandle(Line, Session);
    if (Reply <> '') and not SendSocketLine(FD, Reply) then
      Break;
  end;
end;

function ServeUnixSocket(const SocketPath: string): LongInt;
var
  ListenFD, ClientFD: LongInt;
  Addr: TUnixSockAddr;
  ParentDir: string;
  St: Stat;
  Bound: Boolean;
begin
  ServeUnixSocket := 1;
  Bound := False;
  fpSignal(SIGPIPE, SignalHandler(SIG_IGN));
  if (SocketPath = '') or (Length(SocketPath) >= SizeOf(Addr.path)) then
  begin
    WriteLn(StdErr, 'неприпустимий шлях Unix-сокета');
    Exit;
  end;

  ParentDir := ExtractFileDir(SocketPath);
  fpUmask(&077);
  if (ParentDir <> '') and not ForceDirectories(ParentDir) then
  begin
    WriteLn(StdErr, 'не вдалося створити каталог сокета');
    Exit;
  end;
  if ParentDir <> '' then
  begin
    if (fpLStat(PChar(ParentDir), St) <> 0) or not fpS_ISDIR(St.st_mode) then
    begin
      WriteLn(StdErr, 'каталог сокета не є звичайним каталогом');
      Exit;
    end;
    { Never chmod an existing parent: SocketPath may point into /tmp, /run,
      or another shared directory. Create a dedicated private directory instead. }
    if St.st_uid <> fpGetEUid then
    begin
      WriteLn(StdErr, 'каталог сокета належить іншому користувачу; відмовлено без змін');
      Exit;
    end;
    if (St.st_mode and &077) <> 0 then
    begin
      WriteLn(StdErr, 'каталог сокета не приватний (потрібні права 0700); спільні каталоги не змінюються');
      Exit;
    end;
  end;

  { Прибираємо лише застарілий socket inode. Файли й symlink не чіпаємо. }
  if fpLStat(PChar(SocketPath), St) = 0 then
  begin
    if not fpS_ISSOCK(St.st_mode) then
    begin
      WriteLn(StdErr, 'шлях сокета вже зайнятий не-socket файлом');
      Exit;
    end;
    if fpUnlink(PChar(SocketPath)) <> 0 then
    begin
      WriteLn(StdErr, 'не вдалося прибрати застарілий socket inode');
      Exit;
    end;
  end;
  ListenFD := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if ListenFD < 0 then
  begin
    WriteLn(StdErr, 'не вдалося створити Unix-сокет');
    Exit;
  end;
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.family := AF_UNIX;
  Move(SocketPath[1], Addr.path[0], Length(SocketPath));
  if fpBind(ListenFD, @Addr, SizeOf(Addr)) <> 0 then
  begin
    WriteLn(StdErr, 'bind Unix-сокета завершився помилкою');
    fpClose(ListenFD);
    Exit;
  end;
  Bound := True;
  if fpChmod(PChar(SocketPath), &600) <> 0 then
  begin
    WriteLn(StdErr, 'не вдалося встановити права сокета 0600');
    fpClose(ListenFD);
    fpUnlink(PChar(SocketPath));
    Exit;
  end;
  if fpListen(ListenFD, 8) <> 0 then
  begin
    WriteLn(StdErr, 'listen Unix-сокета завершився помилкою');
    fpClose(ListenFD);
    fpUnlink(PChar(SocketPath));
    Exit;
  end;

  while True do
  begin
    ClientFD := fpAccept(ListenFD, nil, nil);
    if ClientFD < 0 then
      Break;
    ServeClient(ClientFD);
    fpClose(ClientFD);
  end;
  ServeUnixSocket := 0;
  fpClose(ListenFD);
  if Bound then
    fpUnlink(PChar(SocketPath));
end;

var
  Mode: string;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--stdio') then
  begin
    ServeStdio;
    Halt(0);
  end;

  if (ParamCount = 2) and (ParamStr(1) = '--socket') then
  begin
    Mode := ParamStr(2);
    Halt(ServeUnixSocket(Mode));
  end;

  WriteLn(StdErr, 'використання: vy-mcp-server --stdio | --socket /run/wsm/mcp.sock');
  Halt(2);
end.
