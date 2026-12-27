{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Мінімальний MCP JSON-RPC 2.0-сервер для Вишні (#1252, #1256).

  Це ХОСТОВА одиниця: вона тягне fpjson, jsonparser, Classes і BaseUnix,
  тобто нічого з того, що є в ядрі на -Tembedded. Тому ім'я файла має
  суфікс _host, а tools/pascal/wsm_kernel_path_check.pas тримає
  vy_mcp_host у списку HostOnlyUnits. Якщо колись знадобиться інше ім'я -
  спершу переконайтеся, що перевірка шляху ядра бачить цей модуль.

  Підтримує сучасний stateless MCP 2026-07-28 (server/discover та _meta
  на кожному запиті) і legacy initialize 2025-11-25 для старих клієнтів.
  Транспортний шар окремо обмежує рядки й передає сюди рівно одне повідомлення.

  Перший інструмент v0: services.status. Поки нативного реєстру служб немає,
  виклик повертає явний код unavailable і не звертається до стороннього менеджера.
  Немає TCP/HTTP, shell чи запуску зовнішніх команд.
}
unit vy_mcp_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  fpjson, vy_access;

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

var
  { Порожньо - беремо VY_SETTINGS / VY_AUDIT, далі штатні шляхи. }
  McpSettingsPath: string;
  McpAuditPath: string;

{ Завантажує профіль: лише ENOENT означає профіль власника; усі помилки fail-closed. }
function McpLoadAccessProfile(const Path: string; var Profile: TAccessProfile; var Err: string): Boolean;

type
  PAccessProfile = ^TAccessProfile;
  { Інструменти живого столу (vy_agent_host). Виклик повертає nil для чужого імені. }
  TMcpLiveList = procedure(Tools: TJSONArray);
  TMcpLiveCall = function(const Name: string; Args: TJSONObject): TJSONObject;

var
  McpLiveList: TMcpLiveList;
  McpLiveCall: TMcpLiveCall;
  { Чинний профіль у пам'яті столу; nil - читати з файла. }
  McpLiveProfile: PAccessProfile;

{ Обробляє одне JSON-RPC повідомлення. Порожній рядок означає notification. }
function McpHandle(const Message: string; var Session: TMcpSession): string;

{ Строгий розбір JSON без винятків (RFC 8259): перевіряє текст до GetJSON,
  щоб у {$mode fpc} не ловити виняток. }
function JsonWellFormed(const S: string): Boolean;

implementation

uses
  SysUtils, BaseUnix, Classes, jsonparser, vy_audit;

function JsonBoundsOk(const S: string): Boolean;
var
  I, Depth: LongInt;
  InString, Escaped: Boolean;
  Stack: array[0..McpMaxJsonDepth - 1] of Char;
begin
  JsonBoundsOk := False;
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
  JsonBoundsOk := (Depth = 0) and not InString and not Escaped;
end;

function NodeString(Obj: TJSONObject; const Name: string): string;
var
  Data: TJSONData;
begin
  NodeString := '';
  if Obj = nil then
    Exit;
  Data := Obj.Find(Name);
  if (Data <> nil) and (Data.JSONType = jtString) then
    NodeString := Data.AsString;
end;

function CloneNode(const Data: TJSONData): TJSONData;
begin
  if Data = nil then
    CloneNode := TJSONNull.Create
  else
    CloneNode := GetJSON(Data.AsJSON);
end;

function CopyId(const Id: TJSONData): TJSONData;
begin
  if Id = nil then
    CopyId := TJSONNull.Create
  else
    CopyId := CloneNode(Id);
end;

function IdValid(const Id: TJSONData): Boolean;
begin
  IdValid := (Id = nil) or (Id.JSONType in [jtString, jtNumber, jtNull]);
end;

function ErrorReply(const Id: TJSONData; Code: LongInt; const MessageText: string;
  Data: TJSONData): string;
var
  Root, Err: TJSONObject;
begin
  Root := TJSONObject.Create;
  Err := TJSONObject.Create;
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
  ErrorReply := Root.AsJSON;
  Data.Free;
  Err.Free;
  Root.Free;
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
  Root.Add('jsonrpc', '2.0');
  Root.Add('id', CopyId(Id));
  Root.Add('result', Data);
  Data := nil;
  ResultReply := Root.AsJSON;
  Data.Free;
  Root.Free;
end;

function UnsupportedVersion(const Id: TJSONData; const Requested: string): string;
var
  Data: TJSONObject;
  Versions: TJSONArray;
begin
  Data := TJSONObject.Create;
  Versions := TJSONArray.Create;
  Versions.Add(McpProtocolCurrent);
  Versions.Add(McpProtocolLegacy);
  Data.Add('supported', Versions);
  Versions := nil;
  Data.Add('requested', Requested);
  UnsupportedVersion := ErrorReply(Id, -32022, 'Unsupported protocol version', Data);
  Data := nil;
  Versions.Free;
  Data.Free;
end;

function NewServerInfo: TJSONObject;
begin
  NewServerInfo := TJSONObject.Create;
  NewServerInfo.Add('name', 'wsm-vyshnia-mcp');
  NewServerInfo.Add('version', '0.1.0');
end;

function DiscoverResult: TJSONObject;
var
  Caps, Tools, Meta, Info: TJSONObject;
  VersionArray: TJSONArray;
begin
  DiscoverResult := TJSONObject.Create;
  Caps := nil;
  Tools := nil;
  Meta := nil;
  Info := nil;
  VersionArray := nil;
    DiscoverResult.Add('resultType', 'complete');
    DiscoverResult.Add('ttlMs', 0);
    DiscoverResult.Add('cacheScope', 'private');

    VersionArray := TJSONArray.Create;
    VersionArray.Add(McpProtocolCurrent);
    DiscoverResult.Add('supportedVersions', VersionArray);
    VersionArray := nil;

    Caps := TJSONObject.Create;
    Tools := TJSONObject.Create;
    Caps.Add('tools', Tools);
    Tools := nil;
    DiscoverResult.Add('capabilities', Caps);
    Caps := nil;

    Meta := TJSONObject.Create;
    Info := NewServerInfo;
    Meta.Add('io.modelcontextprotocol/serverInfo', Info);
    Info := nil;
    DiscoverResult.Add('_meta', Meta);
    Meta := nil;
    DiscoverResult.Add('instructions',
      'Контракт MCP для host-перевірок; services.status повертає unavailable до появи нативного реєстру служб.');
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
  LegacyInitializeResult := TJSONObject.Create;
  Caps := TJSONObject.Create;
  Tools := TJSONObject.Create;
    LegacyInitializeResult.Add('protocolVersion', Version);
    Caps.Add('tools', Tools);
    Tools := nil;
    LegacyInitializeResult.Add('capabilities', Caps);
    Caps := nil;
    LegacyInitializeResult.Add('serverInfo', NewServerInfo);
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
  Tool.Add('description', 'Повертає стан служб лише через нативний реєстр; доки його не реалізовано, повертає unavailable.');
  Tool.Add('inputSchema', Schema);
  Schema := nil;
  ServiceStatusToolDefinition := Tool;
  Properties.Free;
  Schema.Free;
end;

function McpLoadAccessProfile(const Path: string;
  var Profile: TAccessProfile; var Err: string): Boolean;
var
  FD, ReadCount, Offset, ErrorCode: LongInt;
  St: Stat;
  Text: string;
  Extra: Char;

  function Reject(const MessageText: string): Boolean;
  begin
    AccessNone(Profile);
    Err := MessageText;
    Reject := False;
  end;

  { Читає відкритий FD у Text. Без try..finally: у FPC mode винятків немає,
    тож дескриптор закриває викликач після повернення. }
  function Probe: Boolean;
  begin
    Probe := False;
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
      ReadCount := fpRead(FD, @Text[Offset + 1], Length(Text) - Offset);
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

    { Не дозволяємо файлу вирости після fstat і обійти межу пам'яті. }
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
    Probe := True;
  end;

begin
  AccessFull(Profile);
  Err := '';
  McpLoadAccessProfile := False;

  if Path = '' then
    Exit(Reject('порожній шлях профілю доступу'));

  { Відсутній конфіг - штатний профіль власника. Усі інші помилки open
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

  if not Probe then
  begin
    fpClose(FD);
    Exit(False);
  end;
  fpClose(FD);

  if not AccessParse(Text, Profile, Err) then
  begin
    AccessNone(Profile);
    Exit(False);
  end;
  McpLoadAccessProfile := True;
end;

function LoadAgentAccess(var Profile: TAccessProfile; var Err: string): Boolean;
var
  Path: string;
begin
  if McpLiveProfile <> nil then
  begin
    Profile := McpLiveProfile^;
    Err := '';
    Exit(True);
  end;
  Path := McpSettingsPath;
  if Path = '' then
    Path := GetEnvironmentVariable('VY_SETTINGS');
  if Path = '' then
    Path := '/var/lib/vyshnia/settings.conf';
  LoadAgentAccess := McpLoadAccessProfile(Path, Profile, Err);
end;

function ToolTextResult(const Text: string; IsError: Boolean;
  Structured: TJSONObject): TJSONObject;
var
  Content: TJSONArray;
  Entry: TJSONObject;
begin
  ToolTextResult := TJSONObject.Create;
  Content := TJSONArray.Create;
  Entry := TJSONObject.Create;
  Entry.Add('type', 'text');
  Entry.Add('text', Text);
  Content.Add(Entry);
  ToolTextResult.Add('content', Content);
  ToolTextResult.Add('isError', IsError);
  if Structured <> nil then
    ToolTextResult.Add('structuredContent', Structured);
end;

function ToolErrorResult(const Code, MessageText: string): TJSONObject;
var
  Structured: TJSONObject;
begin
  Structured := TJSONObject.Create;
  Structured.Add('code', Code);
  ToolErrorResult := ToolTextResult(MessageText, True, Structured);
end;

function ToolsListResult(Legacy: Boolean): TJSONObject;
var
  Tools: TJSONArray;
begin
  ToolsListResult := TJSONObject.Create;
  if not Legacy then
  begin
    ToolsListResult.Add('resultType', 'complete');
    ToolsListResult.Add('ttlMs', 0);
    ToolsListResult.Add('cacheScope', 'private');
  end;
  Tools := TJSONArray.Create;
  Tools.Add(ServiceStatusToolDefinition);
  if Assigned(McpLiveList) then
    McpLiveList(Tools);
  ToolsListResult.Add('tools', Tools);
end;

function FindMeta(Params: TJSONObject): TJSONObject;
var
  Data: TJSONData;
begin
  FindMeta := nil;
  if Params = nil then
    Exit;
  Data := Params.Find('_meta');
  if (Data <> nil) and (Data.JSONType = jtObject) then
    FindMeta := TJSONObject(Data);
end;

function MetaVersion(Meta: TJSONObject): string;
begin
  MetaVersion := NodeString(Meta, 'io.modelcontextprotocol/protocolVersion');
end;

function ValidateModernMeta(Meta: TJSONObject; var Version, ErrorText: string): Boolean;
var
  ClientInfoData, ClientCapsData: TJSONData;
  ClientInfo: TJSONObject;
begin
  ValidateModernMeta := False;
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

  ValidateModernMeta := True;
end;

function ModernAllowed(Params: TJSONObject; const Session: TMcpSession;
  var IsLegacy: Boolean; var ErrorText: string): string;
var
  Meta: TJSONObject;
begin
  ModernAllowed := '';
  IsLegacy := False;
  ErrorText := '';
  Meta := FindMeta(Params);
  { Старі клієнти кладуть у _meta своє (progressToken): без protocolVersion це legacy. }
  if (Meta <> nil) and not (Session.LegacyInitialized and (MetaVersion(Meta) = '')) then
  begin
    if not ValidateModernMeta(Meta, ModernAllowed, ErrorText) then
      Exit;
    if ModernAllowed <> McpProtocolCurrent then
    begin
      ErrorText := 'unsupported:' + ModernAllowed;
      Exit;
    end;
    Exit;
  end;

  if Session.LegacyInitialized then
  begin
    IsLegacy := True;
    ModernAllowed := Session.LegacyVersion;
    Exit;
  end;
  ErrorText := 'request requires params._meta or a legacy initialize handshake';
end;

{ Виконує один виклик. Code - те, що піде в журнал. }
function RunTool(const Id: TJSONData; const ToolName: string; Params: TJSONObject;
  Modern: Boolean; var Code: string): string;
var
  ArgumentsData: TJSONData;
  AccessError: string;
  ToolRight: TAgentRight;
  ToolWrite: Boolean;
  AgentAccess: TAccessProfile;
  LiveResult: TJSONObject;

  function Refuse(const RefuseCode, MessageText: string): string;
  begin
    Code := RefuseCode;
    Refuse := ResultReply(Id, ToolErrorResult(RefuseCode, MessageText), Modern);
  end;

begin
  { Вимикач і профіль перевіряються першими, ще до розбору виклику. }
  if not LoadAgentAccess(AgentAccess, AccessError) then
    Exit(Refuse('access_profile_unavailable',
      'Профіль доступу не прочитано; інструмент закрито: ' + AccessError));
  if AgentAccess.Stopped then
    Exit(Refuse('agent_stopped',
      'Людина зупинила агента. Пустити може лише вона у вікні "Доступ агентів".'));

  if (ToolName <> 'services.status') and Assigned(McpLiveCall) and
     ToolRequirement(ToolName, ToolRight, ToolWrite) then
  begin
    ArgumentsData := Params.Find('arguments');
    if (ArgumentsData <> nil) and (ArgumentsData.JSONType <> jtObject) then
    begin
      Code := 'invalid_arguments';
      Exit(ErrorReply(Id, -32602, 'arguments must be an object', nil));
    end;
    case AccessDecide(AgentAccess, ToolRight, ToolWrite) of
      adDeny: Exit(Refuse('access_denied', ToolName + ' заборонено профілем власника.'));
      adAsk: Exit(Refuse('confirmation_required',
        ToolName + ' потребує підтвердження людини; канал підтвердження ще не підключений.'));
    end;
    LiveResult := McpLiveCall(ToolName, TJSONObject(ArgumentsData));
    if LiveResult <> nil then
    begin
      if LiveResult.Get('isError', False) then Code := 'refused' else Code := 'ok';
      Exit(ResultReply(Id, LiveResult, Modern));
    end;
  end;

  if ToolName <> 'services.status' then
  begin
    Code := 'unknown_tool';
    Exit(ErrorReply(Id, -32602, 'Unknown tool: ' + ToolName, nil));
  end;

  ArgumentsData := Params.Find('arguments');
  if ArgumentsData <> nil then
  begin
    Code := 'invalid_arguments';
    if ArgumentsData.JSONType <> jtObject then
      Exit(ErrorReply(Id, -32602, 'services.status arguments must be an object', nil));
    if TJSONObject(ArgumentsData).Count <> 0 then
      Exit(ErrorReply(Id, -32602, 'services.status does not accept arguments', nil));
  end;

  if not ToolRequirement(ToolName, ToolRight, ToolWrite) or ToolWrite then
    Exit(Refuse('not_registered',
      'Інструмент не зареєстрований у моделі прав.'));
  case AccessDecide(AgentAccess, ToolRight, False) of
    adDeny:
      Exit(Refuse('access_denied',
        'Доступ до services.status заборонено профілем власника.'));
    adAsk:
      Exit(Refuse('confirmation_required',
        'services.status потребує підтвердження людини; канал підтвердження ще не підключений.'));
  end;
  { До появи нативного реєстру служб не звертаємося до Shepherd,
    systemd чи зовнішнього менеджера служб. }
  RunTool := Refuse('unavailable',
    'Стан служб недоступний: нативний реєстр служб ще не реалізований.');
end;

{ Кожен виклик іде в журнал (#1255). Без запису відповіді немає: агент не
  діє так, щоб людина не бачила. Інструмент, що змінює стан, мусить
  записати намір ще до дії. }
function AuditedToolCall(const Id: TJSONData; const ToolName: string;
  Params: TJSONObject; Modern: Boolean): string;
var
  Entry: TAuditEntry;
  ArgumentsData: TJSONData;
  Code, Path, Err: string;
  I: LongInt;
  R: TAgentRight;
  Writes: Boolean;
begin

  Entry.Profile := 'owner-agent';
  Entry.Tool := ToolName;
  { Чуже ім'я інструмента не має права зірвати запис. }
  if Length(Entry.Tool) > 128 then
    Entry.Tool := 'invalid-name';
  for I := 1 to Length(Entry.Tool) do
    if not (Entry.Tool[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-', ':']) then
    begin
      Entry.Tool := 'invalid-name';
      Break;
    end;
  Entry.ArgumentsJson := '{}';
  ArgumentsData := Params.Find('arguments');
  if (ArgumentsData <> nil) and (ArgumentsData.JSONType = jtObject) then
    Entry.ArgumentsJson := ArgumentsData.AsJSON;

  Path := McpAuditPath;
  if Path = '' then
    Path := GetEnvironmentVariable('VY_AUDIT');
  if Path = '' then
    Path := '/var/lib/vyshnia/agent-audit.jsonl';
  { Зміна стану записується двічі: намір до дії, наслідок після. }
  if ToolRequirement(ToolName, R, Writes) and Writes then
  begin
    Entry.ResultJson := '{"code":"intent"}';
    Err := AuditAppend(Path, Entry);
    if Err <> '' then
      Exit(ResultReply(Id, ToolErrorResult('audit_unavailable',
        'Намір не записано в журнал, тому дії немає: ' + Err), Modern));
  end;
  AuditedToolCall := RunTool(Id, ToolName, Params, Modern, Code);
  Entry.ResultJson := '{"code":"' + Code + '"}';
  Err := AuditAppend(Path, Entry);
  if Err <> '' then
    AuditedToolCall := ResultReply(Id, ToolErrorResult('audit_unavailable',
      'Виклик не записано в журнал, тому відповіді немає: ' + Err), Modern);
end;

procedure McpSessionInit(var Session: TMcpSession);
begin
  Session.LegacyInitialized := False;
  Session.LegacyVersion := '';
end;

{ Строгий розбір JSON без винятків: у FPC mode немає try, тож коректність
  перевіряється до GetJSON. Граматика RFC 8259. Окрім синтаксису, ловить те,
  на чому GetJSON кидає виняток: дублі ключів (у тім числі після \u),
  самотню високу половину сурогатної пари й наддовге число. }
function JsonWellFormed(const S: string): Boolean;
var
  P, N: LongInt;

  procedure SkipWs;
  begin
    while (P <= N) and (S[P] in [' ', #9, #10, #13]) do
      Inc(P);
  end;

  function HexVal(C: Char): LongInt;
  begin
    case C of
      '0'..'9': HexVal := Ord(C) - Ord('0');
      'a'..'f': HexVal := Ord(C) - Ord('a') + 10;
      'A'..'F': HexVal := Ord(C) - Ord('A') + 10;
    else
      HexVal := -1;
    end;
  end;

  function ReadHex4(var Code: LongInt): Boolean;
  var
    K, D: LongInt;
  begin
    ReadHex4 := False;
    Code := 0;
    if P + 3 > N then
      Exit;
    for K := 0 to 3 do
    begin
      D := HexVal(S[P + K]);
      if D < 0 then
        Exit;
      Code := Code * 16 + D;
    end;
    Inc(P, 4);
    ReadHex4 := True;
  end;

  procedure AppendCodePoint(var Text: string; Code: LongInt);
  begin
    if Code < $80 then
      Text := Text + Chr(Code)
    else if Code < $800 then
      Text := Text + Chr($C0 or (Code shr 6)) + Chr($80 or (Code and $3F))
    else if Code < $10000 then
      Text := Text + Chr($E0 or (Code shr 12)) +
        Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F))
    else
      Text := Text + Chr($F0 or (Code shr 18)) +
        Chr($80 or ((Code shr 12) and $3F)) +
        Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F));
  end;

  { Читає рядок у лапках у Text уже розкодованим: ключі порівнюються за
    значенням, як їх порівнює GetJSON. }
  function ParseString(var Text: string): Boolean;
  var
    Code, Low: LongInt;
  begin
    ParseString := False;
    Text := '';
    if (P > N) or (S[P] <> '"') then
      Exit;
    Inc(P);
    while P <= N do
    begin
      if S[P] = '"' then
      begin
        Inc(P);
        Exit(True);
      end;
      if S[P] = '\' then
      begin
        Inc(P);
        if P > N then
          Exit;
        case S[P] of
          '"': begin Text := Text + '"'; Inc(P); end;
          '\': begin Text := Text + '\'; Inc(P); end;
          '/': begin Text := Text + '/'; Inc(P); end;
          'b': begin Text := Text + #8; Inc(P); end;
          'f': begin Text := Text + #12; Inc(P); end;
          'n': begin Text := Text + #10; Inc(P); end;
          'r': begin Text := Text + #13; Inc(P); end;
          't': begin Text := Text + #9; Inc(P); end;
          'u':
            begin
              Inc(P);
              if not ReadHex4(Code) then
                Exit;
              if (Code >= $D800) and (Code <= $DBFF) then
              begin
                { Висока половина сурогата без пари валить GetJSON. }
                if (P > N) or (S[P] <> '\') then
                  Exit;
                Inc(P);
                if (P > N) or (S[P] <> 'u') then
                  Exit;
                Inc(P);
                if not ReadHex4(Low) then
                  Exit;
                if (Low < $DC00) or (Low > $DFFF) then
                  Exit;
                AppendCodePoint(Text, $10000 + ((Code - $D800) shl 10) + (Low - $DC00));
              end
              else
                AppendCodePoint(Text, Code);
            end;
        else
          Exit;
        end;
      end
      else if S[P] < ' ' then
        Exit
      else
      begin
        Text := Text + S[P];
        Inc(P);
      end;
    end;
  end;

  function ParseNumber: Boolean;
  var
    Start: LongInt;
  begin
    ParseNumber := False;
    Start := P;
    if (P <= N) and (S[P] = '-') then
      Inc(P);
    if P > N then
      Exit;
    if S[P] = '0' then
      Inc(P)
    else if S[P] in ['1'..'9'] then
    begin
      Inc(P);
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end
    else
      Exit;
    if (P <= N) and (S[P] = '.') then
    begin
      Inc(P);
      if (P > N) or not (S[P] in ['0'..'9']) then
        Exit;
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end;
    if (P <= N) and (S[P] in ['e', 'E']) then
    begin
      Inc(P);
      if (P <= N) and (S[P] in ['+', '-']) then
        Inc(P);
      if (P > N) or not (S[P] in ['0'..'9']) then
        Exit;
      while (P <= N) and (S[P] in ['0'..'9']) do
        Inc(P);
    end;
    { GetJSON кидає "Number is not an integer or real number", коли токен
      довший за ~260 символів; беремо 250 із запасом. }
    ParseNumber := (P - Start) <= 250;
  end;

  function ParseValue: Boolean;
  var
    Key, Dummy: string;
    Keys: array of string;
    KeyCount, K: LongInt;
  begin
    ParseValue := False;
    SkipWs;
    if P > N then
      Exit;
    case S[P] of
      '{':
        begin
          Inc(P);
          SkipWs;
          KeyCount := 0;
          Keys := nil;
          if (P <= N) and (S[P] = '}') then
          begin
            Inc(P);
            Exit(True);
          end;
          while True do
          begin
            SkipWs;
            if not ParseString(Key) then
              Exit;
            { GetJSON кидає на дублі ключа, тож і ми відхиляємо. }
            for K := 0 to KeyCount - 1 do
              if Keys[K] = Key then
                Exit;
            SetLength(Keys, KeyCount + 1);
            Keys[KeyCount] := Key;
            Inc(KeyCount);
            SkipWs;
            if (P > N) or (S[P] <> ':') then
              Exit;
            Inc(P);
            if not ParseValue() then
              Exit;
            SkipWs;
            if P > N then
              Exit;
            if S[P] = ',' then
              Inc(P)
            else if S[P] = '}' then
            begin
              Inc(P);
              Exit(True);
            end
            else
              Exit;
          end;
        end;
      '[':
        begin
          Inc(P);
          SkipWs;
          if (P <= N) and (S[P] = ']') then
          begin
            Inc(P);
            Exit(True);
          end;
          while True do
          begin
            if not ParseValue() then
              Exit;
            SkipWs;
            if P > N then
              Exit;
            if S[P] = ',' then
              Inc(P)
            else if S[P] = ']' then
            begin
              Inc(P);
              Exit(True);
            end
            else
              Exit;
          end;
        end;
      '"':
        ParseValue := ParseString(Dummy);
      't':
        begin
          ParseValue := Copy(S, P, 4) = 'true';
          if ParseValue then
            Inc(P, 4);
        end;
      'f':
        begin
          ParseValue := Copy(S, P, 5) = 'false';
          if ParseValue then
            Inc(P, 5);
        end;
      'n':
        begin
          ParseValue := Copy(S, P, 4) = 'null';
          if ParseValue then
            Inc(P, 4);
        end;
    else
      ParseValue := ParseNumber();
    end;
  end;

begin
  P := 1;
  N := Length(S);
  JsonWellFormed := ParseValue();
  if JsonWellFormed then
  begin
    SkipWs;
    JsonWellFormed := P > N;
  end;
end;

function McpDispatch(const Message: string; var Session: TMcpSession;
  Parsed: TJSONData): string;
var
  Root, Params, Meta, Discover, Data: TJSONObject;
  Id, MethodData, ParamsData, VersionData: TJSONData;
  LegacyClientInfoData, LegacyCapsData: TJSONData;
  LegacyClientInfo: TJSONObject;
  MethodName, Version, AuthError, ToolName: string;
  IsLegacy, HasId: Boolean;
begin
Root := TJSONObject(Parsed);
Id := Root.Find('id');
HasId := Id <> nil;
if not IdValid(Id) then
  Exit(ErrorReply(nil, -32600, 'Invalid Request: invalid id', nil));
if NodeString(Root, 'jsonrpc') <> '2.0' then
  Exit(ErrorReply(Id, -32600, 'Invalid Request: jsonrpc must be 2.0', nil));

MethodData := Root.Find('method');
if (MethodData = nil) or (MethodData.JSONType <> jtString) then
  Exit(ErrorReply(Id, -32600, 'Invalid Request: method must be a string', nil));
MethodName := MethodData.AsString;

Params := nil;
ParamsData := Root.Find('params');
if ParamsData <> nil then
begin
  if ParamsData.JSONType <> jtObject then
    Exit(ErrorReply(Id, -32602, 'Invalid params: expected object', nil));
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
    Exit(ErrorReply(Id, -32602, 'server/discover requires params._meta', nil));
  Meta := FindMeta(Params);
  if not ValidateModernMeta(Meta, Version, AuthError) then
    Exit(ErrorReply(Id, -32602, AuthError, nil));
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
    Exit(ErrorReply(Id, -32602, 'initialize requires protocolVersion', nil));
  Version := VersionData.AsString;
  if Version <> McpProtocolLegacy then
    Exit(UnsupportedVersion(Id, Version));
  if (LegacyClientInfoData = nil) or
     (LegacyClientInfoData.JSONType <> jtObject) then
    Exit(ErrorReply(Id, -32602, 'initialize requires clientInfo object', nil));
  LegacyClientInfo := TJSONObject(LegacyClientInfoData);
  if (NodeString(LegacyClientInfo, 'name') = '') or
     (NodeString(LegacyClientInfo, 'version') = '') then
    Exit(ErrorReply(Id, -32602, 'clientInfo requires non-empty name and version', nil));
  if (LegacyCapsData = nil) or (LegacyCapsData.JSONType <> jtObject) then
    Exit(ErrorReply(Id, -32602, 'initialize requires capabilities object', nil));
  Session.LegacyInitialized := True;
  Session.LegacyVersion := McpProtocolLegacy;
  Exit(ResultReply(Id, LegacyInitializeResult(McpProtocolLegacy), False));
end;

if MethodName = 'ping' then
begin
  if not Session.LegacyInitialized then
    Exit(ErrorReply(Id, -32601, 'Method not found: ping (removed in 2026-07-28)', nil));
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
      Exit(ErrorReply(Id, -32600, AuthError, nil));
  end;

  if MethodName = 'tools/list' then
    Exit(ResultReply(Id, ToolsListResult(IsLegacy), Version = McpProtocolCurrent));

  if Params = nil then
    Exit(ErrorReply(Id, -32602, 'tools/call requires params.name', nil));
  ToolName := NodeString(Params, 'name');
  if ToolName = '' then
    Exit(ErrorReply(Id, -32602, 'tools/call requires a non-empty string tool name', nil));
  Exit(AuditedToolCall(Id, ToolName, Params, Version = McpProtocolCurrent));
end;

Exit(ErrorReply(Id, -32601, 'Method not found: ' + MethodName, nil));
end;

function McpHandle(const Message: string; var Session: TMcpSession): string;
var
  Parsed: TJSONData;
begin
  McpHandle := '';
  if not JsonBoundsOk(Message) then
    Exit(ErrorReply(nil, -32700, 'Parse error: message size or nesting limit exceeded', nil));
  if not JsonWellFormed(Message) then
    Exit(ErrorReply(nil, -32700, 'Parse error: invalid JSON', nil));
  Parsed := GetJSON(Message);
  if (Parsed = nil) or (Parsed.JSONType <> jtObject) then
  begin
    Parsed.Free;
    Exit(ErrorReply(nil, -32600, 'Invalid Request: expected JSON object', nil));
  end;
  McpHandle := McpDispatch(Message, Session, Parsed);
  Parsed.Free;
end;

end.
