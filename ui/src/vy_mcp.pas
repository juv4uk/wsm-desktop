{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Мінімальне ядро MCP JSON-RPC 2.0 для Вишні (#1252).

  Підтримує сучасний stateless MCP 2026-07-28 (server/discover та _meta
  на кожному запиті) і legacy initialize 2025-11-25 для старих клієнтів.
  Транспортний шар окремо обмежує рядки й передає сюди рівно одне повідомлення.

  Перший інструмент v0: services.status (лише читання через локальний Shepherd socket).
  Немає TCP/HTTP, shell чи запуску зовнішніх команд.
}
unit vy_mcp;

{$mode objfpc}{$H+}

interface

uses
  vy_access;

const
  McpProtocolCurrent = '2026-07-28';
  McpProtocolLegacy = '2025-11-25';
  McpMaxMessageBytes = 32768;
  McpMaxJsonDepth = 24;

type
  TMcpSession = record
    LegacyInitialized: Boolean;
    LegacyVersion: string[16];
  end;

procedure McpSessionInit(var Session: TMcpSession);

{ Завантажує профіль: лише ENOENT означає профіль власника; усі помилки fail-closed. }
function McpLoadAccessProfile(const Path: string; out Profile: TAccessProfile; out Err: string): Boolean;

{ Обробляє одне JSON-RPC повідомлення. Порожній рядок означає notification. }
function McpHandle(const Message: string; var Session: TMcpSession): string;

implementation

uses
  SysUtils, BaseUnix, Classes, fpjson, jsonparser, vy_shepherd;

function JsonBoundsOk(const S: string): Boolean;
var
  I, Depth: LongInt;
  InString, Escaped: Boolean;
  Stack: array[0..McpMaxJsonDepth - 1] of Char;
begin
  Result := False;
  if (Length(S) = 0) or (Length(S) > McpMaxMessageBytes) then
    Exit;
  Depth := 0;
  InString := False;
  Escaped := False;
  for I := 1 to Length(S) do
  begin
    if InString then
    begin
      if Escaped then
        Escaped := False
      else if S[I] = '\' then
        Escaped := True
      else if S[I] = '"' then
        InString := False;
    end
    else
      case S[I] of
        '"': InString := True;
        '{', '[':
          begin
            if Depth >= McpMaxJsonDepth then
              Exit;
            Stack[Depth] := S[I];
            Inc(Depth);
          end;
        '}', ']':
          begin
            if Depth <= 0 then
              Exit;
            Dec(Depth);
            if ((S[I] = '}') and (Stack[Depth] <> '{')) or
               ((S[I] = ']') and (Stack[Depth] <> '[')) then
              Exit;
          end;
      end;
  end;
  Result := (Depth = 0) and not InString and not Escaped;
end;

function NodeString(Obj: TJSONObject; const Name: string): string;
var
  Data: TJSONData;
begin
  Result := '';
  if Obj = nil then
    Exit;
  Data := Obj.Find(Name);
  if (Data <> nil) and (Data.JSONType = jtString) then
    Result := Data.AsString;
end;

function CloneNode(const Data: TJSONData): TJSONData;
begin
  if Data = nil then
    Result := TJSONNull.Create
  else
    Result := GetJSON(Data.AsJSON);
end;

function CopyId(const Id: TJSONData): TJSONData;
begin
  if Id = nil then
    Result := TJSONNull.Create
  else
    Result := CloneNode(Id);
end;

function IdValid(const Id: TJSONData): Boolean;
begin
  Result := (Id = nil) or (Id.JSONType in [jtString, jtNumber, jtNull]);
end;

function ErrorReply(const Id: TJSONData; Code: LongInt; const MessageText: string;
  Data: TJSONData = nil): string;
var
  Root, Err: TJSONObject;
begin
  Root := TJSONObject.Create;
  Err := TJSONObject.Create;
  try
    Root.Add('jsonrpc', '2.0');
    Root.Add('id', CopyId(Id));
    Err.Add('code', Code);
    Err.Add('message', MessageText);
    if Data <> nil then
    begin
      Err.Add('data', Data);
      Data := nil;
    end;
    Root.Add('error', Err);
    Err := nil;
    Result := Root.AsJSON;
  finally
    Data.Free;
    Err.Free;
    Root.Free;
  end;
end;

function NewServerInfo: TJSONObject; forward;

function ResultReply(const Id: TJSONData; Data: TJSONData; IncludeResultType: Boolean): string;
var
  Root, ResultObject, MetaObject: TJSONObject;
  MetaData: TJSONData;
begin
  if IncludeResultType and (Data <> nil) and (Data.JSONType = jtObject) then
  begin
    ResultObject := TJSONObject(Data);
    if ResultObject.Find('resultType') = nil then
      ResultObject.Add('resultType', 'complete');
    MetaData := ResultObject.Find('_meta');
    if (MetaData <> nil) and (MetaData.JSONType = jtObject) then
      MetaObject := TJSONObject(MetaData)
    else
    begin
      MetaObject := TJSONObject.Create;
      ResultObject.Add('_meta', MetaObject);
    end;
    if MetaObject.Find('io.modelcontextprotocol/serverInfo') = nil then
      MetaObject.Add('io.modelcontextprotocol/serverInfo', NewServerInfo);
  end;
  Root := TJSONObject.Create;
  try
    Root.Add('jsonrpc', '2.0');
    Root.Add('id', CopyId(Id));
    Root.Add('result', Data);
    Data := nil;
    Result := Root.AsJSON;
  finally
    Data.Free;
    Root.Free;
  end;
end;

function UnsupportedVersion(const Id: TJSONData; const Requested: string): string;
var
  Data: TJSONObject;
  Versions: TJSONArray;
begin
  Data := TJSONObject.Create;
  Versions := TJSONArray.Create;
  try
    Versions.Add(McpProtocolCurrent);
    Versions.Add(McpProtocolLegacy);
    Data.Add('supported', Versions);
    Versions := nil;
    Data.Add('requested', Requested);
    Result := ErrorReply(Id, -32022, 'Unsupported protocol version', Data);
    Data := nil;
  finally
    Versions.Free;
    Data.Free;
  end;
end;

function NewServerInfo: TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('name', 'wsm-vyshnia-mcp');
  Result.Add('version', '0.1.0');
end;

function DiscoverResult: TJSONObject;
var
  Caps, Tools, Meta, Info: TJSONObject;
  VersionArray: TJSONArray;
begin
  Result := TJSONObject.Create;
  Caps := nil;
  Tools := nil;
  Meta := nil;
  Info := nil;
  VersionArray := nil;
  try
    Result.Add('resultType', 'complete');
    Result.Add('ttlMs', 0);
    Result.Add('cacheScope', 'private');

    VersionArray := TJSONArray.Create;
    VersionArray.Add(McpProtocolCurrent);
    Result.Add('supportedVersions', VersionArray);
    VersionArray := nil;

    Caps := TJSONObject.Create;
    Tools := TJSONObject.Create;
    Caps.Add('tools', Tools);
    Tools := nil;
    Result.Add('capabilities', Caps);
    Caps := nil;

    Meta := TJSONObject.Create;
    Info := NewServerInfo;
    Meta.Add('io.modelcontextprotocol/serverInfo', Info);
    Info := nil;
    Result.Add('_meta', Meta);
    Meta := nil;
    Result.Add('instructions',
      'Локальний сервер Вишні. У v0 доступний лише services.status (читання); мережевих транспортів і shell немає.');
  except
    Result.Free;
    Result := nil;
    raise;
  end;
  Caps.Free;
  Tools.Free;
  Meta.Free;
  Info.Free;
  VersionArray.Free;
end;

function LegacyInitializeResult(const Version: string): TJSONObject;
var
  Caps, Tools: TJSONObject;
begin
  Result := TJSONObject.Create;
  Caps := TJSONObject.Create;
  Tools := TJSONObject.Create;
  try
    Result.Add('protocolVersion', Version);
    Caps.Add('tools', Tools);
    Tools := nil;
    Result.Add('capabilities', Caps);
    Caps := nil;
    Result.Add('serverInfo', NewServerInfo);
  except
    Result.Free;
    Result := nil;
    raise;
  end;
  Caps.Free;
  Tools.Free;
end;


function ServiceStatusToolDefinition: TJSONObject;
var
  Tool, Schema, Properties: TJSONObject;
begin
  Tool := TJSONObject.Create;
  Schema := TJSONObject.Create;
  Properties := TJSONObject.Create;
  Schema.Add('type', 'object');
  Schema.Add('properties', Properties);
  Properties := nil;
  Schema.Add('additionalProperties', False);
  Tool.Add('name', 'services.status');
  Tool.Add('description',
    'Повертає лише стан служб Shepherd: назви, стани й кількість невдалих запусків. Не повертає журнальних повідомлень, нічого не запускає й не зупиняє.');
  Tool.Add('inputSchema', Schema);
  Schema := nil;
  Result := Tool;
  Properties.Free;
  Schema.Free;
end;

function McpLoadAccessProfile(const Path: string;
  out Profile: TAccessProfile; out Err: string): Boolean;
var
  FD, ReadCount, Offset, ErrorCode: LongInt;
  St: Stat;
  Text: string;
  Extra: Char;

  function Reject(const MessageText: string): Boolean;
  begin
    AccessNone(Profile);
    Err := MessageText;
    Result := False;
  end;

begin
  AccessFull(Profile);
  Err := '';
  Result := False;

  if Path = '' then
    Exit(Reject('порожній шлях профілю доступу'));

  { Відсутній конфіг — штатний профіль власника. Усі інші помилки open
    мають бути fail-closed: не можна трактувати EACCES/ELOOP як відсутність. }
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
  begin
    ErrorCode := fpGetErrno;
    if ErrorCode = ESysENOENT then
      Exit(True);
    Exit(Reject('не вдалося безпечно відкрити профіль доступу (errno ' +
      IntToStr(ErrorCode) + ')'));
  end;

  try
    if fpFStat(FD, St) <> 0 then
    begin
      ErrorCode := fpGetErrno;
      Exit(Reject('не вдалося перевірити файл профілю доступу (errno ' +
        IntToStr(ErrorCode) + ')'));
    end;
    if not fpS_ISREG(St.st_mode) then
      Exit(Reject('профіль доступу має бути звичайним файлом'));
    if (St.st_size < 0) or (St.st_size > 65536) then
      Exit(Reject('файл налаштувань перевищує межу 65536 байтів'));

    SetLength(Text, St.st_size);
    Offset := 0;
    while Offset < Length(Text) do
    begin
      ReadCount := fpRead(FD, PChar(Text) + Offset, Length(Text) - Offset);
      if ReadCount < 0 then
      begin
        ErrorCode := fpGetErrno;
        if ErrorCode = ESysEINTR then
          Continue;
        Exit(Reject('помилка читання профілю доступу (errno ' +
          IntToStr(ErrorCode) + ')'));
      end;
      if ReadCount = 0 then
        Exit(Reject('файл профілю змінився під час читання'));
      Inc(Offset, ReadCount);
    end;

    { Не дозволяємо файлу вирости після fstat і обійти межу памʼяті. }
    repeat
      ReadCount := fpRead(FD, Extra, 1);
      if (ReadCount < 0) and (fpGetErrno = ESysEINTR) then
        Continue;
      Break;
    until False;
    if ReadCount < 0 then
    begin
      ErrorCode := fpGetErrno;
      Exit(Reject('не вдалося завершити читання профілю (errno ' +
        IntToStr(ErrorCode) + ')'));
    end;
    if ReadCount > 0 then
      Exit(Reject('файл налаштувань виріс понад межу 65536 байтів'));
  finally
    fpClose(FD);
  end;

  if not AccessParse(Text, Profile, Err) then
  begin
    AccessNone(Profile);
    Exit(False);
  end;
  Result := True;
end;

function LoadAgentAccess(out Profile: TAccessProfile; out Err: string): Boolean;
var
  Path: string;
begin
  Path := GetEnvironmentVariable('VY_SETTINGS');
  if Path = '' then
    Path := '/var/lib/vyshnia/settings.conf';
  Result := McpLoadAccessProfile(Path, Profile, Err);
end;

function ToolTextResult(const Text: string; IsError: Boolean;
  Structured: TJSONObject = nil): TJSONObject;
var
  Content: TJSONArray;
  Entry: TJSONObject;
begin
  Result := TJSONObject.Create;
  Content := TJSONArray.Create;
  Entry := TJSONObject.Create;
  Entry.Add('type', 'text');
  Entry.Add('text', Text);
  Content.Add(Entry);
  Result.Add('content', Content);
  Result.Add('isError', IsError);
  if Structured <> nil then
    Result.Add('structuredContent', Structured);
end;

function ServicesStatusResult: TJSONObject;
var
  L: TShList;
  Err, Output: string;
  I: LongInt;
  Services: TJSONArray;
  Structured, Item: TJSONObject;
begin
  Err := ShStatus(ShSocketPath, L);
  if Err <> '' then
    Exit(ToolTextResult('Не вдалося прочитати стан Shepherd: ' + Err, True));

  ShSort(L);
  Services := TJSONArray.Create;
  Output := 'Служб у відповіді: ' + IntToStr(L.Total) + LineEnding;
  for I := 0 to L.Count - 1 do
  begin
    Output := Output + ShLine(L.Item[I]) + LineEnding;
    Item := TJSONObject.Create;
    Item.Add('name', string(L.Item[I].Name));
    Item.Add('status', string(L.Item[I].Status));
    Item.Add('state', ShStateName(L.Item[I]));
    Item.Add('enabled', L.Item[I].Enabled);
    Item.Add('respawn', L.Item[I].Respawn);
    Item.Add('oneShot', L.Item[I].OneShot);
    Item.Add('transient', L.Item[I].Transient);
    Item.Add('failures', L.Item[I].Failures);
    Services.Add(Item);
  end;
  Structured := TJSONObject.Create;
  Structured.Add('count', L.Total);
  Structured.Add('truncated', L.Total > L.Count);
  Structured.Add('services', Services);
  Result := ToolTextResult(Output, False, Structured);
end;

function ToolsListResult(Legacy: Boolean): TJSONObject;
var
  Tools: TJSONArray;
begin
  Result := TJSONObject.Create;
  if not Legacy then
  begin
    Result.Add('resultType', 'complete');
    Result.Add('ttlMs', 0);
    Result.Add('cacheScope', 'private');
  end;
  Tools := TJSONArray.Create;
  Tools.Add(ServiceStatusToolDefinition);
  Result.Add('tools', Tools);
end;

function FindMeta(Params: TJSONObject): TJSONObject;
var
  Data: TJSONData;
begin
  Result := nil;
  if Params = nil then
    Exit;
  Data := Params.Find('_meta');
  if (Data <> nil) and (Data.JSONType = jtObject) then
    Result := TJSONObject(Data);
end;

function MetaVersion(Meta: TJSONObject): string;
begin
  Result := NodeString(Meta, 'io.modelcontextprotocol/protocolVersion');
end;

function ValidateModernMeta(Meta: TJSONObject; out Version, ErrorText: string): Boolean;
var
  ClientInfoData, ClientCapsData: TJSONData;
  ClientInfo: TJSONObject;
begin
  Result := False;
  Version := '';
  ErrorText := '';
  if Meta = nil then
  begin
    ErrorText := 'request requires params._meta';
    Exit;
  end;

  Version := MetaVersion(Meta);
  if Version = '' then
  begin
    ErrorText := 'metadata does not declare protocolVersion';
    Exit;
  end;

  ClientInfoData := Meta.Find('io.modelcontextprotocol/clientInfo');
  if ClientInfoData <> nil then
  begin
    if ClientInfoData.JSONType <> jtObject then
    begin
      ErrorText := 'clientInfo must be an object when present';
      Exit;
    end;
    ClientInfo := TJSONObject(ClientInfoData);
    if (NodeString(ClientInfo, 'name') = '') or
       (NodeString(ClientInfo, 'version') = '') then
    begin
      ErrorText := 'clientInfo requires non-empty name and version when present';
      Exit;
    end;
  end;

  ClientCapsData := Meta.Find('io.modelcontextprotocol/clientCapabilities');
  if (ClientCapsData = nil) or (ClientCapsData.JSONType <> jtObject) then
  begin
    ErrorText := 'metadata does not declare clientCapabilities object';
    Exit;
  end;

  Result := True;
end;

function ModernAllowed(Params: TJSONObject; const Session: TMcpSession;
  out IsLegacy: Boolean; out ErrorText: string): string;
var
  Meta: TJSONObject;
begin
  Result := '';
  IsLegacy := False;
  ErrorText := '';
  Meta := FindMeta(Params);
  if Meta <> nil then
  begin
    if not ValidateModernMeta(Meta, Result, ErrorText) then
      Exit;
    if Result <> McpProtocolCurrent then
    begin
      ErrorText := 'unsupported:' + Result;
      Exit;
    end;
    Exit;
  end;

  if Session.LegacyInitialized then
  begin
    IsLegacy := True;
    Result := Session.LegacyVersion;
    Exit;
  end;
  ErrorText := 'request requires params._meta or a legacy initialize handshake';
end;

procedure McpSessionInit(var Session: TMcpSession);
begin
  Session.LegacyInitialized := False;
  Session.LegacyVersion := '';
end;

function McpHandle(const Message: string; var Session: TMcpSession): string;
var
  Parsed: TJSONData;
  Root, Params, Meta, Discover, Data: TJSONObject;
  Id, MethodData, ParamsData, VersionData: TJSONData;
  LegacyClientInfoData, LegacyCapsData: TJSONData;
  LegacyClientInfo: TJSONObject;
  MethodName, Version, AuthError, ToolName, AccessError: string;
  IsLegacy, HasId, ToolWrite: Boolean;
  ArgumentsData: TJSONData;
  Arguments: TJSONObject;
  ToolRight: TAgentRight;
  Decision: TDecision;
  AgentAccess: TAccessProfile;
begin
  Result := '';
  if not JsonBoundsOk(Message) then
    Exit(ErrorReply(nil, -32700, 'Parse error: message size or nesting limit exceeded'));

  Parsed := nil;
  try
    try
      Parsed := GetJSON(Message);
    except
      on Exception do
        Exit(ErrorReply(nil, -32700, 'Parse error: invalid JSON'));
    end;
    if (Parsed = nil) or (Parsed.JSONType <> jtObject) then
      Exit(ErrorReply(nil, -32600, 'Invalid Request: expected JSON object'));
    Root := TJSONObject(Parsed);
    Id := Root.Find('id');
    HasId := Id <> nil;
    if not IdValid(Id) then
      Exit(ErrorReply(nil, -32600, 'Invalid Request: invalid id'));
    if NodeString(Root, 'jsonrpc') <> '2.0' then
      Exit(ErrorReply(Id, -32600, 'Invalid Request: jsonrpc must be 2.0'));

    MethodData := Root.Find('method');
    if (MethodData = nil) or (MethodData.JSONType <> jtString) then
      Exit(ErrorReply(Id, -32600, 'Invalid Request: method must be a string'));
    MethodName := MethodData.AsString;

    Params := nil;
    ParamsData := Root.Find('params');
    if ParamsData <> nil then
    begin
      if ParamsData.JSONType <> jtObject then
        Exit(ErrorReply(Id, -32602, 'Invalid params: expected object'));
      Params := TJSONObject(ParamsData);
    end;

    { Усі notification (без id) залишаються без відповіді, як вимагає JSON-RPC. }
    if not HasId then
    begin
      if MethodName = 'notifications/initialized' then
        Exit('');
      if Copy(MethodName, 1, 14) = 'notifications/' then
        Exit('');
      Exit('');
    end;

    if MethodName = 'server/discover' then
    begin
      if Params = nil then
        Exit(ErrorReply(Id, -32602, 'server/discover requires params._meta'));
      Meta := FindMeta(Params);
      if not ValidateModernMeta(Meta, Version, AuthError) then
        Exit(ErrorReply(Id, -32602, AuthError));
      if Version <> McpProtocolCurrent then
        Exit(UnsupportedVersion(Id, Version));
      Discover := DiscoverResult;
      Exit(ResultReply(Id, Discover, True));
    end;

    if MethodName = 'initialize' then
    begin
      VersionData := nil;
      LegacyClientInfoData := nil;
      LegacyCapsData := nil;
      if Params <> nil then
      begin
        VersionData := Params.Find('protocolVersion');
        LegacyClientInfoData := Params.Find('clientInfo');
        LegacyCapsData := Params.Find('capabilities');
      end;
      if (VersionData = nil) or (VersionData.JSONType <> jtString) then
        Exit(ErrorReply(Id, -32602, 'initialize requires protocolVersion'));
      Version := VersionData.AsString;
      if Version <> McpProtocolLegacy then
        Exit(UnsupportedVersion(Id, Version));
      if (LegacyClientInfoData = nil) or
         (LegacyClientInfoData.JSONType <> jtObject) then
        Exit(ErrorReply(Id, -32602, 'initialize requires clientInfo object'));
      LegacyClientInfo := TJSONObject(LegacyClientInfoData);
      if (NodeString(LegacyClientInfo, 'name') = '') or
         (NodeString(LegacyClientInfo, 'version') = '') then
        Exit(ErrorReply(Id, -32602, 'clientInfo requires non-empty name and version'));
      if (LegacyCapsData = nil) or (LegacyCapsData.JSONType <> jtObject) then
        Exit(ErrorReply(Id, -32602, 'initialize requires capabilities object'));
      Session.LegacyInitialized := True;
      Session.LegacyVersion := McpProtocolLegacy;
      Exit(ResultReply(Id, LegacyInitializeResult(McpProtocolLegacy), False));
    end;

    if MethodName = 'ping' then
    begin
      if not Session.LegacyInitialized then
        Exit(ErrorReply(Id, -32601, 'Method not found: ping (removed in 2026-07-28)'));
      Data := TJSONObject.Create;
      Exit(ResultReply(Id, Data, False));
    end;

    if (MethodName = 'tools/list') or (MethodName = 'tools/call') then
    begin
      Version := ModernAllowed(Params, Session, IsLegacy, AuthError);
      if AuthError <> '' then
      begin
        if Copy(AuthError, 1, 12) = 'unsupported:' then
          Exit(UnsupportedVersion(Id, Copy(AuthError, 13, Length(AuthError))))
        else
          Exit(ErrorReply(Id, -32600, AuthError));
      end;

      if MethodName = 'tools/list' then
        Exit(ResultReply(Id, ToolsListResult(IsLegacy), Version = McpProtocolCurrent));

      if Params = nil then
        Exit(ErrorReply(Id, -32602, 'tools/call requires params.name'));
      ToolName := NodeString(Params, 'name');
      if ToolName = '' then
        Exit(ErrorReply(Id, -32602, 'tools/call requires a non-empty string tool name'));
      if ToolName <> 'services.status' then
        Exit(ErrorReply(Id, -32602, 'Unknown tool: ' + ToolName));

      ArgumentsData := Params.Find('arguments');
      Arguments := nil;
      if ArgumentsData <> nil then
      begin
        if ArgumentsData.JSONType <> jtObject then
          Exit(ErrorReply(Id, -32602, 'services.status arguments must be an object'));
        Arguments := TJSONObject(ArgumentsData);
        if Arguments.Count <> 0 then
          Exit(ErrorReply(Id, -32602, 'services.status does not accept arguments'));
      end;

      if not ToolRequirement(ToolName, ToolRight, ToolWrite) or ToolWrite then
        Exit(ResultReply(Id, ToolTextResult('Інструмент не зареєстрований у моделі прав.', True),
          Version = McpProtocolCurrent));
      if not LoadAgentAccess(AgentAccess, AccessError) then
        Exit(ResultReply(Id, ToolTextResult('Профіль доступу не прочитано; інструмент закрито: ' + AccessError, True),
          Version = McpProtocolCurrent));
      Decision := AccessDecide(AgentAccess, ToolRight, False);
      case Decision of
        adDeny:
          Exit(ResultReply(Id, ToolTextResult('Доступ до services.status заборонено профілем власника.', True),
            Version = McpProtocolCurrent));
        adAsk:
          Exit(ResultReply(Id, ToolTextResult('services.status потребує підтвердження людини; канал підтвердження ще не підключений.', True),
            Version = McpProtocolCurrent));
      end;
      Exit(ResultReply(Id, ServicesStatusResult, Version = McpProtocolCurrent));
    end;

    Exit(ErrorReply(Id, -32601, 'Method not found: ' + MethodName));
  finally
    Parsed.Free;
  end;
end;

end.
