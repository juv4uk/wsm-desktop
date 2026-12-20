{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_mcp_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, BaseUnix, fpjson, jsonparser, vy_access, vy_mcp_host;

var
  Checks, Failures: LongInt;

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

function ParseReply(const Text: string): TJSONObject;
var
  Data: TJSONData;
begin
  Result := nil;
  Data := GetJSON(Text);
  if (Data = nil) or (Data.JSONType <> jtObject) then
  begin
    Data.Free;
    Exit;
  end;
  Result := TJSONObject(Data);
end;

function ErrorCode(const Text: string): LongInt;
var
  Root, Err: TJSONObject;
  Data: TJSONData;
begin
  Result := 0;
  Root := ParseReply(Text);
  if Root = nil then
    Exit;
  try
    Data := Root.Find('error');
    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      Err := TJSONObject(Data);
      Data := Err.Find('code');
      if Data <> nil then
        Result := Data.AsInteger;
    end;
  finally
    Root.Free;
  end;
end;

procedure TestAccessProfileFileHandling;
var
  Profile: TAccessProfile;
  Err, TempBase, MissingPath, LinkPath, TargetPath, TempDir, DeniedDir, SettingsPath: string;
  LinkCreated, DirCreated, SettingsCreated: Boolean;
  FD: LongInt;
  SettingsText: string;
begin
  TempDir := IncludeTrailingPathDelimiter(GetTempDir(False));
  TempBase := 'wsm-mcp-access-' + IntToStr(fpGetPid);
  MissingPath := TempDir + TempBase + '-missing';
  LinkPath := TempDir + TempBase + '-link';
  TargetPath := TempDir + TempBase + '-target-missing';
  DeniedDir := TempDir + TempBase + '-denied';
  fpUnlink(PChar(MissingPath));
  fpUnlink(PChar(LinkPath));
  fpRmdir(PChar(DeniedDir));

  SettingsPath := TempDir + TempBase + '-settings';
  fpUnlink(PChar(SettingsPath));

  Check('лише справд╕ в╕дсутн╕й конф╕г да╓ проф╕ль власника',
    McpLoadAccessProfile(MissingPath, Profile, Err) and
    (AccessDecide(Profile, arServices, False) = adAllow));

  SettingsText := 'access.agent.services=none' + #10;
  FD := fpOpen(PChar(SettingsPath), O_WRONLY or O_CREAT or O_EXCL, &600);
  SettingsCreated := FD >= 0;
  if SettingsCreated then
  begin
    if fpWrite(FD, @SettingsText[1], Length(SettingsText)) <> Length(SettingsText) then
      SettingsCreated := False;
    fpClose(FD);
  end;
  Check('звичайний файл ╕з проф╕лем чита╓ться й застосову╓ться',
    SettingsCreated and McpLoadAccessProfile(SettingsPath, Profile, Err) and
    (AccessDecide(Profile, arServices, False) = adDeny));
  fpUnlink(PChar(SettingsPath));

  Check('порожн╕й шлях конф╕гурац╕╖ закрива╓ доступ',
    (not McpLoadAccessProfile('', Profile, Err)) and
    (AccessDecide(Profile, arServices, False) = adDeny));

  Check('каталог зам╕сть конф╕гурац╕╖ закрива╓ доступ',
    (not McpLoadAccessProfile(GetTempDir(False), Profile, Err)) and
    (AccessDecide(Profile, arServices, False) = adDeny));

  DirCreated := fpMkdir(PChar(DeniedDir), &000) = 0;
  Check('каталог без права проходу створено', DirCreated);
  if DirCreated then
  begin
    Check('EACCES не перетворю╓ться на повний проф╕ль',
      (not McpLoadAccessProfile(DeniedDir + '/settings.conf', Profile, Err)) and
      (AccessDecide(Profile, arServices, False) = adDeny));
    fpChmod(PChar(DeniedDir), &700);
    fpRmdir(PChar(DeniedDir));
  end;

  LinkCreated := fpSymlink(PChar(TargetPath), PChar(LinkPath)) = 0;
  Check('тестовий битий symlink створено', LinkCreated);
  if LinkCreated then
  begin
    Check('symlink не маску╓ться п╕д в╕дсутн╕й конф╕г ╕ закрива╓ доступ',
      (not McpLoadAccessProfile(LinkPath, Profile, Err)) and
      (AccessDecide(Profile, arServices, False) = adDeny));
    fpUnlink(PChar(LinkPath));
  end;
end;

procedure Run;
var
  Session, Other: TMcpSession;
  Reply, Request: string;
  Root, ResultObj, Meta, Tool, Info: TJSONObject;
  Data, StructuredData: TJSONData;
  ExpectedServiceCode: string;
begin
  { Без WSM_MCP_EXPECT_SERVICE_CODE беремо те, що да╓ типовий прог╕н:
    VY_SETTINGS не задано, штатного файла нема╓, ENOENT - це проф╕ль
    власника, ╕ services.status в╕дпов╕да╓ unavailable. Заборонний
    проф╕ль перев╕ря╓ться окремо, з явним WSM_MCP_EXPECT_SERVICE_CODE. }
  ExpectedServiceCode := GetEnvironmentVariable('WSM_MCP_EXPECT_SERVICE_CODE');
  if ExpectedServiceCode = '' then
    ExpectedServiceCode := 'unavailable';
  McpSessionInit(Session);
  McpSessionInit(Other);
  TestAccessProfileFileHandling;

  Request :=
    '{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta":{' +
    '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
    '"io.modelcontextprotocol/clientCapabilities":{}}}}';
  Reply := McpHandle(Request, Session);
  Root := ParseReply(Reply);
  Check('сучасний server/discover поверта╓ JSON-RPC result', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('discover вказу╓ resultType complete ╕ cache hints', (Data <> nil) and
      (Data.JSONType = jtObject) and
      (TJSONObject(Data).Get('resultType', '') = 'complete') and
      (TJSONObject(Data).Get('ttlMs', -1) = 0) and
      (TJSONObject(Data).Get('cacheScope', '') = 'private'));
    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      ResultObj := TJSONObject(Data);
      Data := ResultObj.Find('supportedVersions');
      Check('discover оголошу╓ лише сучасну stateless верс╕ю',
        (Data <> nil) and (Data.JSONType = jtArray) and
        (TJSONArray(Data).Count = 1) and
        (TJSONArray(Data).Strings[0] = McpProtocolCurrent));
      Meta := nil;
      Data := ResultObj.Find('_meta');
      if (Data <> nil) and (Data.JSONType = jtObject) then
        Meta := TJSONObject(Data);
      Info := nil;
      if Meta <> nil then
      begin
        Data := Meta.Find('io.modelcontextprotocol/serverInfo');
        if (Data <> nil) and (Data.JSONType = jtObject) then
          Info := TJSONObject(Data);
      end;
      Check('discover поверта╓ serverInfo', Info <> nil);
      Check('discover serverInfo ма╓ стаб╕льн╕ name ╕ version',
        (Info <> nil) and (Info.Get('name', '') = 'wsm-vyshnia-mcp') and
        (Info.Get('version', '') = '0.1.0'));
    end;
    Root.Free;
  end;

  Check('server/discover вимага╓ params._meta',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":9,"method":"server/discover"}',
      Other)) = -32602);
  Check('server/discover не прийма╓ top-level _meta зам╕сть params._meta',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":10,"method":"server/discover",' +
      '"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}',
      Other)) = -32602);

  Reply := McpHandle(
    '{"jsonrpc":"2.0","id":"m1","method":"tools/list","params":{"_meta":{' +
    '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
    '"io.modelcontextprotocol/clientCapabilities":{}}}}',
    Session);
  Root := ParseReply(Reply);
  Check('сучасний tools/list доступний з╕ stateless _meta', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('каталог м╕стить один read-only ╕нструмент, complete ╕ приватно кешу╓ться',
      (Data <> nil) and (Data.JSONType = jtObject) and
      (TJSONObject(Data).Get('resultType', '') = 'complete') and
      (TJSONObject(Data).Get('ttlMs', -1) = 0) and
      (TJSONObject(Data).Get('cacheScope', '') = 'private') and
      (TJSONObject(Data).Find('tools') <> nil) and
      (TJSONArray(TJSONObject(Data).Find('tools')).Count = 1));
    ResultObj := nil;
    if (Data <> nil) and (Data.JSONType = jtObject) then
      ResultObj := TJSONObject(Data);
    Info := nil;
    if (ResultObj <> nil) and (ResultObj.Find('_meta') <> nil) and
       (TJSONObject(ResultObj.Find('_meta')).Find(
        'io.modelcontextprotocol/serverInfo') <> nil) then
    begin
      Data := TJSONObject(ResultObj.Find('_meta')).Find(
        'io.modelcontextprotocol/serverInfo');
      if Data.JSONType = jtObject then
        Info := TJSONObject(Data);
    end;
    Check('tools/list поверта╓ serverInfo у result _meta', Info <> nil);
    Check('tools/list serverInfo ма╓ т╕ сам╕ name ╕ version',
      (Info <> nil) and (Info.Get('name', '') = 'wsm-vyshnia-mcp') and
      (Info.Get('version', '') = '0.1.0'));
    if (ResultObj <> nil) and (ResultObj.Find('tools') <> nil) and
       (TJSONArray(ResultObj.Find('tools')).Count = 1) then
    begin
      Tool := TJSONObject(TJSONArray(ResultObj.Find('tools')).Items[0]);
      Data := Tool.Find('inputSchema');
      Check('services.status ма╓ порожню схему аргумент╕в ╕ забороня╓ зайв╕ поля',
        (Tool.Get('name', '') = 'services.status') and (Data <> nil) and
        (Data.JSONType = jtObject) and
        (TJSONObject(Data).Get('type', '') = 'object') and
        (TJSONObject(Data).Get('additionalProperties', True) = False) and
        (TJSONObject(Data).Find('properties') <> nil) and
        (TJSONObject(TJSONObject(Data).Find('properties')).Count = 0));
    end;
    Root.Free;
  end;

  Check('modern ping вилучено з редакц╕╖ 2026-07-28',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":13,"method":"ping","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32601);
  Check('legacy ping доступний лише п╕сля initialize',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":14,"method":"ping"}', Other)) = -32601);

  Check('legacy initialize в╕дхиля╓ в╕дсутн╕й clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":15,"method":"initialize","params":{' +
      '"protocolVersion":"2025-11-25","capabilities":{}}}',
      Other)) = -32602);
  Check('legacy initialize в╕дхиля╓ в╕дсутн╕й capabilities',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":16,"method":"initialize","params":{' +
      '"protocolVersion":"2025-11-25",' +
      '"clientInfo":{"name":"legacy-test","version":"1"}}}',
      Other)) = -32602);
  Reply := McpHandle(
    '{"jsonrpc":"2.0","id":2,"method":"initialize","params":{' +
    '"protocolVersion":"2025-11-25",' +
    '"clientInfo":{"name":"legacy-test","version":"1"},"capabilities":{}}}',
    Session);
  Root := ParseReply(Reply);
  Check('legacy initialize 2025-11-25 працю╓', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('initialize узгоджу╓ protocolVersion',
      (Data <> nil) and (Data.JSONType = jtObject) and
      (TJSONObject(Data).Get('protocolVersion', '') = McpProtocolLegacy));
    Root.Free;
  end;

  Check('legacy notifications/initialized не створю╓ в╕дпов╕д╕',
    McpHandle('{"jsonrpc":"2.0","method":"notifications/initialized"}', Session) = '');
  Reply := McpHandle('{"jsonrpc":"2.0","id":18,"method":"ping"}', Session);
  Root := ParseReply(Reply);
  Check('legacy ping працю╓ п╕сля initialize', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('legacy ping поверта╓ порожн╕й result без modern resultType',
      (Data <> nil) and (Data.JSONType = jtObject) and
      (TJSONObject(Data).Count = 0));
    Root.Free;
  end;

  Reply := McpHandle('{"jsonrpc":"2.0","id":3,"method":"tools/list"}', Session);
  Check('legacy session викону╓ tools/list без _meta', ErrorCode(Reply) = 0);

  Check('╕нша сес╕я не успадкову╓ legacy initialize',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":4,"method":"tools/list"}', Other)) = -32600);
  Check('сучасний запит дозволя╓ в╕дсутн╕й рекомендований clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":11,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = 0);
  Check('сучасний запит в╕дхиля╓ некоректний наявний clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":17,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":"bad",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32600);
  Check('сучасний запит в╕дхиля╓ в╕дсутн╕й clientCapabilities',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":12,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"}}}}',
      Other)) = -32600);
  Check('нев╕дома верс╕я поверта╓ UnsupportedProtocolVersionError',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":5,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"1900-01-01",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Session)) = -32022);

  Check('services.status в╕дхиля╓ нев╕дом╕ аргументи',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":20,"method":"tools/call","params":{' +
      '"name":"services.status","arguments":{"unexpected":true},"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32602);

  Reply := McpHandle(
    '{"jsonrpc":"2.0","id":21,"method":"tools/call","params":{' +
    '"name":"services.status","arguments":{},"_meta":{' +
    '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
    '"io.modelcontextprotocol/clientCapabilities":{}}}}',
    Other);
  Root := ParseReply(Reply);
  Check('services.status поверта╓ MCP tool result', (Root <> nil) and
    (Root.Find('result') <> nil) and
    (TJSONObject(Root.Find('result')).Find('isError') <> nil));
  if Root <> nil then
  begin
    Data := Root.Find('result');
    StructuredData := nil;
    if (Data <> nil) and (Data.JSONType = jtObject) then
      StructuredData := TJSONObject(Data).Find('structuredContent');
    Check('services.status поверта╓ оч╕куваний код доступу або стану',
      (Data <> nil) and (Data.JSONType = jtObject) and
      TJSONObject(Data).Get('isError', False) and
      (StructuredData <> nil) and (StructuredData.JSONType = jtObject) and
      (TJSONObject(StructuredData).Get('code', '') = ExpectedServiceCode));
    Root.Free;
  end;

  Check('нев╕домий ╕нструмент поверта╓ Invalid params',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":6,"method":"tools/call",' +
      '"params":{"name":"not-installed","arguments":{},"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32602);
  Check('нев╕домий метод поверта╓ Method not found',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":7,"method":"eval"}', Other)) = -32601);
  Check('некоректний JSON поверта╓ Parse error',
    ErrorCode(McpHandle('{"jsonrpc":', Other)) = -32700);
  Check('пов╕домлення понад межу в╕дхиля╓ться',
    ErrorCode(McpHandle(StringOfChar(' ', McpMaxMessageBytes + 1), Other)) = -32700);
  Check('надм╕рна вкладен╕сть в╕дхиля╓ться',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":8,"method":"ping","params":' +
      StringOfChar('[', McpMaxJsonDepth + 1) + '0' +
      StringOfChar(']', McpMaxJsonDepth + 1) + '}', Other)) = -32700);
  Check('notification нев╕домого методу не отриму╓ в╕дпов╕д╕',
    McpHandle('{"jsonrpc":"2.0","method":"unknown/notification"}', Other) = '');
end;

begin
  Run;
  WriteLn('Перев╕рок: ', Checks, '; помилок: ', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_MCP_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('VY_MCP_SELFTEST_FAIL');
  Halt(1);
end.
