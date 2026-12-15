{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_mcp_socket_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, BaseUnix, Sockets;

function SendAll(FD: LongInt; const S: string): Boolean;
var
  Offset, N: LongInt;
begin
  Offset := 0;
  Result := False;
  while Offset < Length(S) do
  begin
    N := fpSend(FD, @S[Offset + 1], Length(S) - Offset, 0);
    if N <= 0 then
      Exit(False);
    Inc(Offset, N);
  end;
  Result := True;
end;

function ReadLine(FD: LongInt; out S: string): Boolean;
var
  C: Char;
  N: LongInt;
begin
  S := '';
  Result := False;
  while True do
  begin
    N := fpRecv(FD, @C, 1, 0);
    if N <= 0 then
      Exit(False);
    if C = #10 then
      Exit(True);
    if C <> #13 then
    begin
      if Length(S) >= 32768 then
        Exit(False);
      S := S + C;
    end;
  end;
end;

var
  FD: LongInt;
  Addr: TUnixSockAddr;
  Path, Response: string;
begin
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: vy-mcp-socket-selftest /path/to/socket');
    Halt(2);
  end;
  Path := ParamStr(1);
  if (Path = '') or (Length(Path) >= SizeOf(Addr.path)) then
    Halt(2);

  FD := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if FD < 0 then
    Halt(1);
  try
    FillChar(Addr, SizeOf(Addr), 0);
    Addr.family := AF_UNIX;
    Move(Path[1], Addr.path[0], Length(Path));
    if fpConnect(FD, @Addr, SizeOf(Addr)) <> 0 then
      Halt(1);

    if not SendAll(FD,
      '{"jsonrpc":"2.0","id":1,"method":"server/discover",' +
      '"params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"socket-selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}' + #10) then
      Halt(1);
    if not ReadLine(FD, Response) then
      Halt(1);
    if (Pos('"supportedVersions"', Response) = 0) or
       (Pos('"serverInfo"', Response) = 0) then
      Halt(1);

    if not SendAll(FD,
      '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"socket-selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}' + #10) then
      Halt(1);
    if not ReadLine(FD, Response) then
      Halt(1);
    if (Pos('"resultType":"complete"', Response) = 0) or
       (Pos('"name":"services.status"', Response) = 0) then
      Halt(1);

    WriteLn('MCP_UNIX_SOCKET_OK');
  finally
    fpClose(FD);
  end;
end.
