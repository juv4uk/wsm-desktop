{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Клієнтська перевірка живого AF_UNIX-сокета: підключається до вже
  запущеного vy_mcp_server_host --socket і вимагає відповідей
  server/discover і tools/list.

  Це не самотест у сенсі ui/tests/vy_*_selftest.lpr: без шляху до
  сокета він нічого не перевіряє, тому загальний glob самотестів у
  .github/workflows/ui-core.yml його не підхоплює. Запускається явно з
  .github/workflows/mcp-server.yml після старту сервера. }
program vy_mcp_socket_check;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, BaseUnix, Sockets, fpjson, jsonparser, cwstring;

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

function ObjectField(const Node: TJSONData; const Name: string): TJSONData;
begin
  Result := nil;
  if (Node <> nil) and (Node.JSONType = jtObject) then
    Result := TJSONObject(Node).Find(Name);
end;

function StringFieldEquals(const Node: TJSONData; const Name, Expected: string): Boolean;
var
  Field: TJSONData;
begin
  Field := ObjectField(Node, Name);
  Result := (Field <> nil) and (Field.JSONType = jtString) and
    (Field.AsString = Expected);
end;

var
  FD: LongInt;
  Addr: TUnixSockAddr;
  Path, Response: string;
  Parsed, ResultData, MetaData, ToolsData, ToolData: TJSONData;
begin
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: vy-mcp-socket-check /path/to/socket');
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
    Parsed := GetJSON(Response);
    try
      ResultData := ObjectField(Parsed, 'result');
      MetaData := ObjectField(ResultData, '_meta');
      if (ObjectField(ResultData, 'supportedVersions') = nil) or
         (ObjectField(MetaData, 'io.modelcontextprotocol/serverInfo') = nil) then
        Halt(1);
    finally
      Parsed.Free;
    end;

    if not SendAll(FD,
      '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"socket-selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}' + #10) then
      Halt(1);
    if not ReadLine(FD, Response) then
      Halt(1);
    Parsed := GetJSON(Response);
    try
      ResultData := ObjectField(Parsed, 'result');
      ToolsData := ObjectField(ResultData, 'tools');
      if not StringFieldEquals(ResultData, 'resultType', 'complete') or
         (ToolsData = nil) or (ToolsData.JSONType <> jtArray) or
         (TJSONArray(ToolsData).Count = 0) then
        Halt(1);
      ToolData := TJSONArray(ToolsData).Items[0];
      if not StringFieldEquals(ToolData, 'name', 'services.status') then
        Halt(1);
    finally
      Parsed.Free;
    end;

    WriteLn('MCP_UNIX_SOCKET_OK');
  finally
    fpClose(FD);
  end;
end.
