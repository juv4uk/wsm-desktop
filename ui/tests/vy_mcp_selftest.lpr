{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_mcp_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, BaseUnix, fpjson, jsonparser, vy_access, vy_mcp_host, cwstring;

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

  Check('лише справді відсутній конфіг дає профіль власника',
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
  Check('звичайний файл із профілем читається й застосовується',
    SettingsCreated and McpLoadAccessProfile(SettingsPath, Profile, Err) and
    (AccessDecide(Profile, arServices, False) = adDeny));
  fpUnlink(PChar(SettingsPath));

  Check('порожній шлях конфігурації закриває доступ',
    (not McpLoadAccessProfile('', Profile, Err)) and
    (AccessDecide(Profile, arServices, False) = adDeny));

  Check('каталог замість конфігурації закриває доступ',
    (not McpLoadAccessProfile(GetTempDir(False), Profile, Err)) and
    (AccessDecide(Profile, arServices, False) = adDeny));

  DirCreated := fpMkdir(PChar(DeniedDir), &000) = 0;
  Check('каталог без права проходу створено', DirCreated);
  if DirCreated then
  begin
    Check('EACCES не перетворюється на повний профіль',
      (not McpLoadAccessProfile(DeniedDir + '/settings.conf', Profile, Err)) and
      (AccessDecide(Profile, arServices, False) = adDeny));
    fpChmod(PChar(DeniedDir), &700);
    fpRmdir(PChar(DeniedDir));
  end;

  LinkCreated := fpSymlink(PChar(TargetPath), PChar(LinkPath)) = 0;
  Check('тестовий битий symlink створено', LinkCreated);
  if LinkCreated then
  begin
    Check('symlink не маскується під відсутній конфіг і закриває доступ',
      (not McpLoadAccessProfile(LinkPath, Profile, Err)) and
      (AccessDecide(Profile, arServices, False) = adDeny));
    fpUnlink(PChar(LinkPath));
  end;
end;

function WriteText(const Path, Text: string): Boolean;
var
  FD: LongInt;
begin
  fpUnlink(PChar(Path));
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_EXCL, &600);
  Result := (FD >= 0) and (fpWrite(FD, @Text[1], Length(Text)) = Length(Text));
  if FD >= 0 then
    fpClose(FD);
end;

function ReadText(const Path: string): string;
var
  FD, N: LongInt;
  Buf: array[0..4095] of Char;
  Part: string;
begin
  Result := '';
  FD := fpOpen(PChar(Path), O_RDONLY);
  if FD < 0 then
    Exit;
  repeat
    N := fpRead(FD, Buf, SizeOf(Buf));
    if N > 0 then
    begin
      SetString(Part, PChar(@Buf[0]), N);
      Result := Result + Part;
    end;
  until N <= 0;
  fpClose(FD);
end;

procedure TestStopAndAudit;
const
  Call =
    '{"jsonrpc":"2.0","id":30,"method":"tools/call","params":{' +
    '"name":"services.status","arguments":{},"_meta":{' +
    '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientCapabilities":{}}}}';
var
  Session: TMcpSession;
  Base, Settings, Journal, OldSettings, OldJournal, Reply: string;
begin
  OldSettings := McpSettingsPath;
  OldJournal := McpAuditPath;
  Base := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-mcp-stop-' + IntToStr(fpGetPid);
  Settings := Base + '.conf';
  Journal := Base + '.jsonl';
  fpUnlink(PChar(Journal));
  McpSessionInit(Session);

  Check('налаштування з вимикачем записані',
    WriteText(Settings, 'access.agent.stop=on' + #10));
  McpSettingsPath := Settings;
  McpAuditPath := Journal;
  Reply := McpHandle(Call, Session);
  Check('зупинений агент отримує agent_stopped', Pos('"agent_stopped"', Reply) > 0);
  Check('відмова зупиненому теж у журналі',
    (Pos('services.status', ReadText(Journal)) > 0) and
    (Pos('agent_stopped', ReadText(Journal)) > 0));

  McpAuditPath := Base + '-no-such-dir/journal.jsonl';
  Reply := McpHandle(Call, Session);
  Check('без журналу інструмент не відповідає', Pos('"audit_unavailable"', Reply) > 0);

  fpUnlink(PChar(Settings));
  fpUnlink(PChar(Journal));
  McpSettingsPath := OldSettings;
  McpAuditPath := OldJournal;
end;

procedure Run;
var
  Session, Other: TMcpSession;
  Reply, Request: string;
  Root, ResultObj, Meta, Tool, Info: TJSONObject;
  Data, StructuredData: TJSONData;
  ExpectedServiceCode: string;
begin
  { Без WSM_MCP_EXPECT_SERVICE_CODE беремо те, що дає типовий прогін:
    VY_SETTINGS не задано, штатного файла немає, ENOENT - це профіль
    власника, і services.status відповідає unavailable. Заборонний
    профіль перевіряється окремо, з явним WSM_MCP_EXPECT_SERVICE_CODE. }
  ExpectedServiceCode := GetEnvironmentVariable('WSM_MCP_EXPECT_SERVICE_CODE');
  if ExpectedServiceCode = '' then
    ExpectedServiceCode := 'unavailable';
  McpSessionInit(Session);
  McpSessionInit(Other);
  { Журнал самотесту - тимчасовий, не системний. }
  McpAuditPath := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-mcp-selftest-' + IntToStr(fpGetPid) + '.jsonl';
  TestAccessProfileFileHandling;
  TestStopAndAudit;

  Request :=
    '{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta":{' +
    '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
    '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
    '"io.modelcontextprotocol/clientCapabilities":{}}}}';
  Reply := McpHandle(Request, Session);
  Root := ParseReply(Reply);
  Check('сучасний server/discover повертає JSON-RPC result', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('discover вказує resultType complete і cache hints', (Data <> nil) and
      (Data.JSONType = jtObject) and
      (TJSONObject(Data).Get('resultType', '') = 'complete') and
      (TJSONObject(Data).Get('ttlMs', -1) = 0) and
      (TJSONObject(Data).Get('cacheScope', '') = 'private'));
    if (Data <> nil) and (Data.JSONType = jtObject) then
    begin
      ResultObj := TJSONObject(Data);
      Data := ResultObj.Find('supportedVersions');
      Check('discover оголошує лише сучасну stateless версію',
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
      Check('discover повертає serverInfo', Info <> nil);
      Check('discover serverInfo має стабільні name і version',
        (Info <> nil) and (Info.Get('name', '') = 'wsm-vyshnia-mcp') and
        (Info.Get('version', '') = '0.1.0'));
    end;
    Root.Free;
  end;

  Check('server/discover вимагає params._meta',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":9,"method":"server/discover"}',
      Other)) = -32602);
  Check('server/discover не приймає top-level _meta замість params._meta',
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
  Check('сучасний tools/list доступний зі stateless _meta', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('каталог містить один read-only інструмент, complete і приватно кешується',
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
    Check('tools/list повертає serverInfo у result _meta', Info <> nil);
    Check('tools/list serverInfo має ті самі name і version',
      (Info <> nil) and (Info.Get('name', '') = 'wsm-vyshnia-mcp') and
      (Info.Get('version', '') = '0.1.0'));
    if (ResultObj <> nil) and (ResultObj.Find('tools') <> nil) and
       (TJSONArray(ResultObj.Find('tools')).Count = 1) then
    begin
      Tool := TJSONObject(TJSONArray(ResultObj.Find('tools')).Items[0]);
      Data := Tool.Find('inputSchema');
      Check('services.status має порожню схему аргументів і забороняє зайві поля',
        (Tool.Get('name', '') = 'services.status') and (Data <> nil) and
        (Data.JSONType = jtObject) and
        (TJSONObject(Data).Get('type', '') = 'object') and
        (TJSONObject(Data).Get('additionalProperties', True) = False) and
        (TJSONObject(Data).Find('properties') <> nil) and
        (TJSONObject(TJSONObject(Data).Find('properties')).Count = 0));
    end;
    Root.Free;
  end;

  Check('modern ping вилучено з редакції 2026-07-28',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":13,"method":"ping","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32601);
  Check('legacy ping доступний лише після initialize',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":14,"method":"ping"}', Other)) = -32601);

  Check('legacy initialize відхиляє відсутній clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":15,"method":"initialize","params":{' +
      '"protocolVersion":"2025-11-25","capabilities":{}}}',
      Other)) = -32602);
  Check('legacy initialize відхиляє відсутній capabilities',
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
  Check('legacy initialize 2025-11-25 працює', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('initialize узгоджує protocolVersion',
      (Data <> nil) and (Data.JSONType = jtObject) and
      (TJSONObject(Data).Get('protocolVersion', '') = McpProtocolLegacy));
    Root.Free;
  end;

  Check('legacy notifications/initialized не створює відповіді',
    McpHandle('{"jsonrpc":"2.0","method":"notifications/initialized"}', Session) = '');
  Reply := McpHandle('{"jsonrpc":"2.0","id":18,"method":"ping"}', Session);
  Root := ParseReply(Reply);
  Check('legacy ping працює після initialize', Root <> nil);
  if Root <> nil then
  begin
    Data := Root.Find('result');
    Check('legacy ping повертає порожній result без modern resultType',
      (Data <> nil) and (Data.JSONType = jtObject) and
      (TJSONObject(Data).Count = 0));
    Root.Free;
  end;

  Reply := McpHandle('{"jsonrpc":"2.0","id":3,"method":"tools/list"}', Session);
  Check('legacy session виконує tools/list без _meta', ErrorCode(Reply) = 0);

  Check('інша сесія не успадковує legacy initialize',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":4,"method":"tools/list"}', Other)) = -32600);
  Check('сучасний запит дозволяє відсутній рекомендований clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":11,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = 0);
  Check('сучасний запит відхиляє некоректний наявний clientInfo',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":17,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":"bad",' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32600);
  Check('сучасний запит відхиляє відсутній clientCapabilities',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":12,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"}}}}',
      Other)) = -32600);
  Check('невідома версія повертає UnsupportedProtocolVersionError',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":5,"method":"tools/list","params":{"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"1900-01-01",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Session)) = -32022);

  Check('services.status відхиляє невідомі аргументи',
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
  Check('services.status повертає MCP tool result', (Root <> nil) and
    (Root.Find('result') <> nil) and
    (TJSONObject(Root.Find('result')).Find('isError') <> nil));
  if Root <> nil then
  begin
    Data := Root.Find('result');
    StructuredData := nil;
    if (Data <> nil) and (Data.JSONType = jtObject) then
      StructuredData := TJSONObject(Data).Find('structuredContent');
    Check('services.status повертає очікуваний код доступу або стану',
      (Data <> nil) and (Data.JSONType = jtObject) and
      TJSONObject(Data).Get('isError', False) and
      (StructuredData <> nil) and (StructuredData.JSONType = jtObject) and
      (TJSONObject(StructuredData).Get('code', '') = ExpectedServiceCode));
    Root.Free;
  end;

  Check('невідомий інструмент повертає Invalid params',
    ErrorCode(McpHandle(
      '{"jsonrpc":"2.0","id":6,"method":"tools/call",' +
      '"params":{"name":"not-installed","arguments":{},"_meta":{' +
      '"io.modelcontextprotocol/protocolVersion":"2026-07-28",' +
      '"io.modelcontextprotocol/clientInfo":{"name":"selftest","version":"1"},' +
      '"io.modelcontextprotocol/clientCapabilities":{}}}}',
      Other)) = -32602);
  Check('невідомий метод повертає Method not found',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":7,"method":"eval"}', Other)) = -32601);
  Check('некоректний JSON повертає Parse error',
    ErrorCode(McpHandle('{"jsonrpc":', Other)) = -32700);
  Check('повідомлення понад межу відхиляється',
    ErrorCode(McpHandle(StringOfChar(' ', McpMaxMessageBytes + 1), Other)) = -32700);
  Check('надмірна вкладеність відхиляється',
    ErrorCode(McpHandle('{"jsonrpc":"2.0","id":8,"method":"ping","params":' +
      StringOfChar('[', McpMaxJsonDepth + 1) + '0' +
      StringOfChar(']', McpMaxJsonDepth + 1) + '}', Other)) = -32700);
  Check('notification невідомого методу не отримує відповіді',
    McpHandle('{"jsonrpc":"2.0","method":"unknown/notification"}', Other) = '');
end;

begin
  Run;
  fpUnlink(PChar(McpAuditPath));
  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_MCP_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('VY_MCP_SELFTEST_FAIL');
  Halt(1);
end.
