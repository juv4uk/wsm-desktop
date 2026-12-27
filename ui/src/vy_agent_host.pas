{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Агент на живому столі (#1251, #1256).

  Стіл, запущений з --agent, слухає локальний unix-сокет і говорить MCP. Агент
  бачить кадр і діє тими самими подіями, що й людина: мишею та клавішами. Права,
  вимикач і журнал спільні з vy_mcp_host. Мережі немає: лише сокет 0600 у
  приватному каталозі власника.

  Власні права агент змінити не може: поки відкрите вікно "Доступ агентів",
  його події не приймаються.

  Модуль хостовий (BaseUnix, fpjson); у ядро не входить.
}
unit vy_agent_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_frame, vy_events, vy_region, vy_wm_menu, vy_wm_windows;

function AgentSocketPath: string;
{ Відкриває сокет. '' або текст помилки. }
function AgentListen: string;
{ Приймає клієнта й виконує щонайбільше один запит, коли попередні події вже
  оброблені. F - щойно намальований кадр. }
procedure AgentPoll(const Wm: TWm; const F: TFrame);
{ Наступна подія агента. Викликати раз на оберт циклу, щоб захист вікна прав
  перевірявся між подіями. }
function AgentPop(const Wm: TWm; var E: TEvent): Boolean;
{ Виконує відкладену дію агента над столом (команда програми, вікно). True, якщо
  стіл змінився. Викликати в циклі поряд з AgentPop. }
function AgentApply(var Wm: TWm; var Damage: TRegion): Boolean;
{ Файл, який агент може читати, але не змінювати: налаштування з його правами. }
procedure AgentProtect(const Path: string);
procedure AgentClose;
{ Міст stdio <-> сокет для MCP-клієнта (vyshnia-m0 --mcp). Повертає код виходу. }
function AgentBridge: LongInt;

{ Кадр у PNG (два кольори, логічний розмір): те, що бачить screen.read. }
function FramePng(const F: TFrame): RawByteString;

implementation

uses
  vy_fb   { кольори кадру для PNG: потрібні й там, де агента нема }
  {$IFDEF LINUX}, BaseUnix, Sockets, fpjson, vy_access, vy_mcp_host, vy_mcp_json, vy_os,
    vy_app, vy_core, vy_cmd, vy_actions, vy_cells, vy_ctrl{$ENDIF};

function Be32(V: LongWord): RawByteString;
begin
  SetLength(Be32, 4);
  Be32[1] := AnsiChar(V shr 24);
  Be32[2] := AnsiChar((V shr 16) and $FF);
  Be32[3] := AnsiChar((V shr 8) and $FF);
  Be32[4] := AnsiChar(V and $FF);
end;

function Crc32(const S: RawByteString): LongWord;
var
  I, K: LongInt;
begin
  Crc32 := $FFFFFFFF;
  for I := 1 to Length(S) do
  begin
    Crc32 := Crc32 xor Ord(S[I]);
    for K := 1 to 8 do
      if (Crc32 and 1) <> 0 then
        Crc32 := (Crc32 shr 1) xor $EDB88320
      else
        Crc32 := Crc32 shr 1;
  end;
  Crc32 := Crc32 xor $FFFFFFFF;
end;

function Chunk(const Kind, Data: RawByteString): RawByteString;
begin
  Chunk := Be32(Length(Data)) + Kind + Data + Be32(Crc32(Kind + Data));
end;

function FramePng(const F: TFrame): RawByteString;
const
  Magic: array[0..7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);
var
  W, H, X, Y, Stride, At, N, I: LongInt;
  Raw, Z, Head, Pal: RawByteString;
  S1, S2: LongWord;
begin
  W := FrameW(F);
  H := FrameH(F);
  Stride := 1 + (W + 7) div 8;
  SetLength(Raw, Stride * H);
  FillChar(Raw[1], Length(Raw), 0);
  for Y := 0 to H - 1 do
    for X := 0 to W - 1 do
      if FrameGet(F, X, Y) then
      begin
        At := Y * Stride + 2 + X div 8;
        Raw[At] := AnsiChar(Ord(Raw[At]) or ($80 shr (X and 7)));
      end;
  { zlib без стискання: блоки stored по 65535 байтів і Adler-32 }
  Z := #$78#$01;
  At := 1;
  repeat
    N := Length(Raw) - At + 1;
    if N > 65535 then N := 65535;
    if At + N > Length(Raw) then Z := Z + #1 else Z := Z + #0;
    Z := Z + AnsiChar(N and $FF) + AnsiChar(N shr 8) +
      AnsiChar((not N) and $FF) + AnsiChar(((not N) shr 8) and $FF) + Copy(Raw, At, N);
    Inc(At, N);
  until At > Length(Raw);
  S1 := 1; S2 := 0;
  for I := 1 to Length(Raw) do
  begin
    S1 := (S1 + Ord(Raw[I])) mod 65521;
    S2 := (S2 + S1) mod 65521;
  end;
  Z := Z + Be32((S2 shl 16) or S1);
  Head := Be32(W) + Be32(H) + #1#3#0#0#0;       { 1 біт, палітра }
  Pal := AnsiChar(PaperR) + AnsiChar(PaperG) + AnsiChar(PaperB) +
    AnsiChar(InkR) + AnsiChar(InkG) + AnsiChar(InkB);
  SetLength(FramePng, 8);
  Move(Magic, FramePng[1], 8);
  FramePng := FramePng + Chunk('IHDR', Head) + Chunk('PLTE', Pal) + Chunk('IDAT', Z) +
    Chunk('IEND', '');
end;

{$IFNDEF LINUX}

function AgentSocketPath: string;
begin
  AgentSocketPath := '';
end;

function AgentListen: string;
begin
  AgentListen := 'агент на живому столі є лише на Linux';
end;

procedure AgentPoll(const Wm: TWm; const F: TFrame);
begin
end;

function AgentPop(const Wm: TWm; var E: TEvent): Boolean;
begin
  AgentPop := False;
end;

function AgentApply(var Wm: TWm; var Damage: TRegion): Boolean;
begin
  AgentApply := False;
end;

procedure AgentProtect(const Path: string);
begin
end;

procedure AgentClose;
begin
end;

function AgentBridge: LongInt;
begin
  AgentBridge := 1;
end;

{$ELSE}

const
  MaxText = 2000;

type
  TUnixAddr = record
    Family: Word;
    Path: array[0..107] of AnsiChar;
  end;

var
  Listener: LongInt = -1;
  Client: LongInt = -1;
  Session: TMcpSession;
  Input: RawByteString = '';
  Pending: array of TEvent;
  PendingAt: LongInt = 0;
  CurWm: ^TWm;
  CurF: ^TFrame;
  Op: LongInt = 0;               { 1 дія, 2 закрити, 3 підняти, 4 пересунути вікно }
  OpApp, OpCmd, OpId, OpX, OpY: LongInt;
  Protected_: string = '';

function AgentSocketPath: string;
var
  N: string;
begin
  AgentSocketPath := string(fpGetEnv('VY_AGENT_SOCKET'));
  if AgentSocketPath <> '' then Exit;
  Str(fpGetUid, N);
  AgentSocketPath := '/tmp/vyshnia-agent-' + N + '/agent.sock';
end;

function AccessWindowOpen(const Wm: TWm): Boolean;
var
  I: LongInt;
begin
  AccessWindowOpen := False;
  if Wm.AccessId = 0 then Exit;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Wm.AccessId then Exit(True);
end;

procedure Push(const E: TEvent);
begin
  SetLength(Pending, Length(Pending) + 1);
  Pending[High(Pending)] := E;
end;

function AgentPop(const Wm: TWm; var E: TEvent): Boolean;
begin
  AgentPop := False;
  if PendingAt >= Length(Pending) then Exit;
  { Людина зупинила агента або відкрила права: черга відкидається. }
  if AgentProfile.Stopped or AccessWindowOpen(Wm) then
  begin
    SetLength(Pending, 0);
    PendingAt := 0;
    Exit;
  end;
  E := Pending[PendingAt];
  Inc(PendingAt);
  if PendingAt >= Length(Pending) then
  begin
    SetLength(Pending, 0);
    PendingAt := 0;
  end;
  AgentPop := True;
end;

{ ---- інструменти ---- }

function ToolSchema(const Name, Description, Properties: string): TJSONObject;
begin
  ToolSchema := TJSONObject.Create;
  ToolSchema.Add('name', Name);
  ToolSchema.Add('description', Description);
  ToolSchema.Add('inputSchema', GetJSON(UTF8Encode(UnicodeString(
    '{"type":"object","additionalProperties":false,"properties":{' + Properties + '}}'))));
end;

procedure ListTools(Tools: TJSONArray);
begin
  Tools.Add(ToolSchema('screen.read',
    'Кадр живого столу "Вишні" як PNG. Координати пікселів збігаються з input.pointer.', ''));
  Tools.Add(ToolSchema('windows.list', 'Вікна столу: назва, положення, чи згорнуте.', ''));
  Tools.Add(ToolSchema('screen.text', 'Текст вікон і відкритого меню: без розпізнавання з картинки.', ''));
  Tools.Add(ToolSchema('actions.list', 'Усі дії всіх програм: app, id, назва, чи доступна.', ''));
  Tools.Add(ToolSchema('actions.run', 'Виконати дію з actions.list.',
    '"app":{"type":"integer"},"id":{"type":"string"}'));
  Tools.Add(ToolSchema('windows.open', 'Підняти вікно (і розгорнути зі згорнутого).', '"id":{"type":"integer"}'));
  Tools.Add(ToolSchema('windows.close', 'Закрити вікно.', '"id":{"type":"integer"}'));
  Tools.Add(ToolSchema('windows.move', 'Пересунути вікно.',
    '"id":{"type":"integer"},"x":{"type":"integer"},"y":{"type":"integer"}'));
  Tools.Add(ToolSchema('packages.list', 'Встановлені пакети з перевіреними картками.', ''));
  Tools.Add(ToolSchema('files.list', 'Вміст теки.', '"path":{"type":"string"}'));
  Tools.Add(ToolSchema('files.read', 'Текстовий файл до 256 КіБ.', '"path":{"type":"string"}'));
  Tools.Add(ToolSchema('files.write', 'Записати текстовий файл (замінює вміст).',
    '"path":{"type":"string"},"text":{"type":"string"}'));
  Tools.Add(ToolSchema('files.delete', 'Видалити один файл або порожню теку.', '"path":{"type":"string"}'));
  Tools.Add(ToolSchema('input.pointer',
    'Миша: action = move | click | double | right | down | up; x, y у пікселях кадру.',
    '"action":{"type":"string"},"x":{"type":"integer"},"y":{"type":"integer"}'));
  Tools.Add(ToolSchema('input.key',
    'Клавіатура: keys - список сполучень ("enter", "ctrl+w", "alt+tab", "super", "f10"); ' +
    'text - набрати ASCII-текст. Українські літери: перемкнути розкладку "layout".',
    '"keys":{"type":"array","items":{"type":"string"}},"text":{"type":"string"}'));
end;

function Base64(const S: RawByteString): RawByteString;
const
  A: string[64] = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  I, O, N, V: LongInt;
begin
  N := Length(S);
  SetLength(Base64, ((N + 2) div 3) * 4);
  I := 1; O := 1;
  while I <= N do
  begin
    V := Ord(S[I]) shl 16;
    if I + 1 <= N then V := V or (Ord(S[I + 1]) shl 8);
    if I + 2 <= N then V := V or Ord(S[I + 2]);
    Base64[O] := A[(V shr 18) + 1];
    Base64[O + 1] := A[((V shr 12) and 63) + 1];
    if I + 1 <= N then Base64[O + 2] := A[((V shr 6) and 63) + 1] else Base64[O + 2] := '=';
    if I + 2 <= N then Base64[O + 3] := A[(V and 63) + 1] else Base64[O + 3] := '=';
    Inc(I, 3);
    Inc(O, 4);
  end;
end;

function TextItem(const Text: string): TJSONObject;
begin
  TextItem := TJSONObject.Create;
  TextItem.Add('type', 'text');
  TextItem.Add('text', Text);
end;

function Answer(const Text: string; IsError: Boolean): TJSONObject; overload;
var
  Content: TJSONArray;
begin
  Content := TJSONArray.Create;
  Content.Add(TextItem(Text));
  Answer := TJSONObject.Create;
  Answer.Add('content', Content);
  Answer.Add('isError', IsError);
end;

function Answer(const Text: string): TJSONObject; overload;
begin
  Answer := Answer(Text, False);
end;

function ScreenRead: TJSONObject;
var
  Content: TJSONArray;
  Image: TJSONObject;
  W, H: string;
begin
  Str(FrameW(CurF^), W);
  Str(FrameH(CurF^), H);
  Image := TJSONObject.Create;
  Image.Add('type', 'image');
  Image.Add('data', Base64(FramePng(CurF^)));
  Image.Add('mimeType', 'image/png');
  Content := TJSONArray.Create;
  Content.Add(Image);
  Content.Add(TextItem('кадр ' + W + 'x' + H));
  ScreenRead := TJSONObject.Create;
  ScreenRead.Add('content', Content);
  ScreenRead.Add('isError', False);
end;

function Num(N: LongInt): string;
begin
  Str(N, Num);
end;

function WindowsList: TJSONObject;
var
  I: LongInt;
  Line, Out_: string;
  X, Y, W, H: string;
begin
  Out_ := '';
  for I := 0 to CurWm^.Count - 1 do
  begin
    Str(CurWm^.Win[I].X, X);
    Str(CurWm^.Win[I].Y, Y);
    Str(CurWm^.Win[I].W, W);
    Str(CurWm^.Win[I].H, H);
    Line := 'id=' + Num(CurWm^.Win[I].Id) + ' ' + string(CurWm^.Win[I].Title) + ': x=' + X + ' y=' + Y + ' ' + W + 'x' + H;
    if CurWm^.Win[I].Minimized then Line := Line + ' (згорнуте)';
    Out_ := Out_ + Line + LineEnding;
  end;
  if Out_ = '' then Out_ := 'вікон немає';
  WindowsList := Answer(Out_);
end;

function Pointing(Args: TJSONObject): TJSONObject;
var
  Action: string;
  X, Y: LongInt;
begin
  Action := '';
  X := -1; Y := -1;
  if Args <> nil then
  begin
    Action := Args.Get('action', '');
    X := Args.Get('x', -1);
    Y := Args.Get('y', -1);
  end;
  if (X < 0) or (Y < 0) or (X >= FrameW(CurF^)) or (Y >= FrameH(CurF^)) then
    Exit(Answer('x і y мають бути в межах кадру', True));
  if (Action <> 'move') and (Action <> 'click') and (Action <> 'double') and
     (Action <> 'right') and (Action <> 'down') and (Action <> 'up') then
    Exit(Answer('невідома дія миші', True));
  Push(MakeMouse(evMouseMove, X, Y));
  if (Action = 'click') or (Action = 'double') or (Action = 'down') then
    Push(MakeMouse(evMouseDown, X, Y));
  if (Action = 'click') or (Action = 'double') or (Action = 'up') then
    Push(MakeMouse(evMouseUp, X, Y));
  if Action = 'double' then
  begin
    Push(MakeMouse(evMouseDouble, X, Y));
    Push(MakeMouse(evMouseUp, X, Y));
  end;
  if Action = 'right' then
  begin
    Push(MakeMouse(evMouseMenu, X, Y));
    Push(MakeMouse(evMouseUp, X, Y));
  end;
  Pointing := Answer('прийнято');
end;

function Keys(Args: TJSONObject): TJSONObject;
var
  List: TJSONData;
  Events: array of TEvent;
  Text: string;
  I, Key, Mods: LongInt;
  C: AnsiChar;

  procedure Add(AKey, AMods: LongInt);
  begin
    SetLength(Events, Length(Events) + 1);
    Events[High(Events)] := MakeKey(AKey, AMods);
  end;

begin
  Events := nil;
  List := nil;
  Text := '';
  if Args <> nil then
  begin
    List := Args.Find('keys');
    Text := Args.Get('text', '');
  end;
  if List <> nil then
  begin
    if (List.JSONType <> jtArray) or (TJSONArray(List).Count > MaxText) then
      Exit(Answer('keys має бути списком', True));
    for I := 0 to TJSONArray(List).Count - 1 do
    begin
      if (TJSONArray(List).Items[I].JSONType <> jtString) or
         not ParseBinding(TJSONArray(List).Items[I].AsString, Key, Mods) then
        Exit(Answer('невідома клавіша в keys', True));
      Add(Key, Mods);
    end;
  end;
  if Length(Text) > MaxText then Exit(Answer('text задовгий', True));
  for I := 1 to Length(Text) do
  begin
    C := AnsiChar(Ord(Text[I]));
    if Ord(Text[I]) > 126 then Exit(Answer('text приймає лише ASCII', True));
    case C of
      #10: Add(kEnter, 0);
      #9: Add(kTab, 0);
      ' ': Add(kSpace, 0);
      'A'..'Z': Add(Ord(C) + 32, modShift);
      #33..#64, #91..#126: Add(Ord(C), 0);
    end;
  end;
  if Length(Events) = 0 then Exit(Answer('нема чого натискати', True));
  for I := 0 to High(Events) do Push(Events[I]);
  Keys := Answer('прийнято');
end;

{ ---- дії, вікна, текст, файли ---- }

const
  MaxFile = 256 * 1024;

{ Рядок системи (UTF-8) як шлях ОС. }
function OsPath(const S: string): AnsiString;
begin
  OsPath := UTF8Encode(UnicodeString(S));
end;

procedure AgentProtect(const Path: string);
begin
  Protected_ := Path;
end;

function SameFile(const A, B: string): Boolean;
var
  Sa, Sb: Stat;
begin
  if B = '' then Exit(False);
  if A = B then Exit(True);
  SameFile := (fpStat(OsPath(A), Sa) = 0) and (fpStat(OsPath(B), Sb) = 0) and
    (Sa.st_dev = Sb.st_dev) and (Sa.st_ino = Sb.st_ino);
end;

type
  TSystemCommand = record
    Id: string;
    Cmd: LongInt;
    Caption: string;
  end;

const
  { Команди самого стола: у моделі дій програм їх нема. app = -1. }
  SystemCommands: array[0..12] of TSystemCommand = (
    (Id: 'files';      Cmd: cmFiles;        Caption: 'Вишня Командер'),
    (Id: 'settings';   Cmd: cmSettings;     Caption: 'Налаштування'),
    (Id: 'tasks';      Cmd: cmTaskMgr;      Caption: 'Диспетчер завдань'),
    (Id: 'dashboard';  Cmd: cmDashboard;    Caption: 'Щиток'),
    (Id: 'screen';     Cmd: cmScreen;       Caption: 'Екран'),
    (Id: 'search';     Cmd: cmActionSearch; Caption: 'Знайти дію'),
    (Id: 'attention';  Cmd: cmAttention;    Caption: 'Увага'),
    (Id: 'menu';       Cmd: cmMenu;         Caption: 'Меню'),
    (Id: 'dock';       Cmd: cmDock;         Caption: 'Док'),
    (Id: 'home';       Cmd: cmHomeView;     Caption: 'Додому'),
    (Id: 'zoom';       Cmd: cmZoom;         Caption: 'Розгорнути вікно'),
    (Id: 'next';       Cmd: cmNextWindow;   Caption: 'Наступне вікно'),
    (Id: 'quit';       Cmd: cmQuit;         Caption: 'Вийти зі стола'));

function ActionsList: TJSONObject;
var
  P, I, Cmd: LongInt;
  Hit: TAppSearchHit;
  Name: ShortString;
  A: TActionSpec;
  Out_, State: string;
begin
  Out_ := '';
  for I := 0 to High(SystemCommands) do
    Out_ := Out_ + 'app=-1 id=' + SystemCommands[I].Id + ' | Стіл | ' + SystemCommands[I].Caption + LineEnding;
  for I := 0 to AppUserMax - 1 do
    if AppDeclared(AppFirstUser + I) then
      Out_ := Out_ + 'app=-1 id=open.' + Num(AppFirstUser + I) + ' | відкрити програму' + LineEnding;
  for P := 0 to AppMax - 1 do
    for I := 0 to AppActionCount(P) - 1 do
    begin
      Hit.App := P;
      Hit.ActionIndex := I;
      Hit.Score := 0;
      if not AppSearchActionInfo(Hit, Name, A, Cmd) then Continue;
      State := '';
      if A.Availability = aaDisabled then State := ' [недоступна: ' + string(A.DisabledReason) + ']';
      Out_ := Out_ + 'app=' + Num(P) + ' id=' + string(A.Identifier) + ' | ' + string(Name) +
        ' | ' + string(A.Caption) + State + LineEnding;
    end;
  if Out_ = '' then Out_ := 'дій немає';
  ActionsList := Answer(Out_);
end;

function ActionsRun(Args: TJSONObject): TJSONObject;
var
  P, I, Cmd: LongInt;
  Id: string;
  Hit: TAppSearchHit;
  Name: ShortString;
  A: TActionSpec;
begin
  P := -1;
  Id := '';
  if Args <> nil then
  begin
    P := Args.Get('app', -1);
    Id := Args.Get('id', '');
  end;
  if (P < -1) or (P >= AppMax) then Exit(Answer('невідома програма', True));
  if Op <> 0 then Exit(Answer('попередня дія ще виконується', True));
  if P = -1 then
  begin
    Cmd := -1;
    for I := 0 to High(SystemCommands) do
      if SystemCommands[I].Id = Id then Cmd := SystemCommands[I].Cmd;
    for I := 0 to AppUserMax - 1 do
      if AppDeclared(AppFirstUser + I) and (Id = 'open.' + Num(AppFirstUser + I)) then
        Cmd := CmdLaunch + I;
    if Cmd < 0 then Exit(Answer('такої дії нема; дивіться actions.list', True));
    Op := 5;
    OpCmd := Cmd;
    Exit(Answer('прийнято', False));
  end;
  for I := 0 to AppActionCount(P) - 1 do
  begin
    Hit.App := P;
    Hit.ActionIndex := I;
    Hit.Score := 0;
    if AppSearchActionInfo(Hit, Name, A, Cmd) and (string(A.Identifier) = Id) then
    begin
      if A.Availability = aaDisabled then
        Exit(Answer('дія недоступна: ' + string(A.DisabledReason), True));
      Op := 1;
      OpApp := P;
      OpCmd := Cmd;
      Exit(Answer('прийнято', False));
    end;
  end;
  ActionsRun := Answer('такої дії нема; дивіться actions.list', True);
end;

function WindowOp(Kind: LongInt; Args: TJSONObject): TJSONObject;
var
  I, Id: LongInt;
begin
  Id := 0;
  if Args <> nil then Id := Args.Get('id', 0);
  if Op <> 0 then Exit(Answer('попередня дія ще виконується', True));
  for I := 0 to CurWm^.Count - 1 do
    if CurWm^.Win[I].Id = Id then
    begin
      Op := Kind;
      OpId := Id;
      if Kind = 4 then
      begin
        OpX := Args.Get('x', CurWm^.Win[I].X);
        OpY := Args.Get('y', CurWm^.Win[I].Y);
        if (OpX < 0) or (OpY < MenuBarH) or (OpX >= CurWm^.ScreenW) or (OpY >= CurWm^.ScreenH) then
        begin
          Op := 0;
          Exit(Answer('x і y мають лишати вікно на екрані, нижче стрічки меню', True));
        end;
      end;
      Exit(Answer('прийнято', False));
    end;
  WindowOp := Answer('нема вікна з таким id; дивіться windows.list', True);
end;

function AgentApply(var Wm: TWm; var Damage: TRegion): Boolean;
var
  I, Kind: LongInt;
begin
  AgentApply := False;
  if Op = 0 then Exit;
  Kind := Op;
  Op := 0;
  { Та сама межа, що й для введення: зупинений агент чи відкриті права - нічого. }
  if AgentProfile.Stopped or AccessWindowOpen(Wm) then Exit;
  AgentApply := True;
  if Kind = 5 then
    RunAction(Wm, OpCmd, Damage)
  else if Kind = 1 then
  begin
    if AppOwns(OpApp) then
    begin
      WmRaiseApp(Wm, OpApp, Damage);
      WmPostAppCmd(Wm, OpApp, OpCmd);
    end
    else
    begin
      WmRaiseApp(Wm, OpApp, Damage);
      RunAction(Wm, OpCmd, Damage);
    end;
  end
  else if WmRaiseWindow(Wm, OpId, Damage) or
          ((Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Id = OpId)) then
  begin
    if Kind = 2 then
      RunAction(Wm, cmClose, Damage)
    else if Kind = 4 then
      for I := 0 to Wm.Count - 1 do
        if Wm.Win[I].Id = OpId then
        begin
          Wm.Win[I].X := OpX;
          Wm.Win[I].Y := OpY;
        end;
  end;
  { Команда програми з ~власною~ чергою виконується тут, як після пошуку дій. }
  AppDispatch(Wm, Damage);
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
end;

function ScreenText: TJSONObject;
var
  I, C, R, K, J: LongInt;
  Out_, Line: string;
  U: UnicodeString;
  G: PCellGrid;
  D: PDialog;
begin
  Out_ := '';
  if CurWm^.MenuOpen and (CurWm^.MenuSel >= 0) then
  begin
    Out_ := '== меню ' + string(CurWm^.MenuName[CurWm^.MenuSel]) + LineEnding;
    for I := 0 to CurWm^.MenuCount[CurWm^.MenuSel] - 1 do
      Out_ := Out_ + string(CurWm^.MenuItems[CurWm^.MenuSel, I].Text) + LineEnding;
  end;
  for I := 0 to CurWm^.Count - 1 do
  begin
    if CurWm^.Win[I].Minimized then Continue;
    Out_ := Out_ + '== вікно ' + Num(CurWm^.Win[I].Id) + ': ' + string(CurWm^.Win[I].Title) + LineEnding;
    G := CurWm^.Win[I].Grid;
    D := CurWm^.Win[I].Dlg;
    if G <> nil then
      for R := 0 to G^.Rows - 1 do
      begin
        U := '';
        for C := 0 to G^.Cols - 1 do
        begin
          K := G^.Cell[R * G^.Cols + C].Ch;
          if (K <= 0) or (K > $FFFF) then K := 32;
          U := U + WideChar(K);
        end;
        while (U <> '') and (U[Length(U)] = ' ') do SetLength(U, Length(U) - 1);
        if U <> '' then
        begin
          Line := string(UTF8Encode(U));
          Out_ := Out_ + Line + LineEnding;
        end;
      end;
    if D <> nil then
      for C := 0 to D^.Count - 1 do
      begin
        if D^.Ctl[C].Text <> '' then Out_ := Out_ + string(D^.Ctl[C].Text) + LineEnding;
        for J := 0 to D^.Ctl[C].ItemCount - 1 do
          Out_ := Out_ + '  - ' + string(D^.Ctl[C].Items[J]) + LineEnding;
      end;
  end;
  if Out_ = '' then Out_ := 'тексту на столі немає';
  ScreenText := Answer(Out_);
end;

function PackagesList: TJSONObject;
var
  I: LongInt;
  Out_: string;
begin
  Out_ := '';
  for I := 0 to CurWm^.DeskPackages.Count - 1 do
    Out_ := Out_ + CurWm^.DeskPackages.Items[I].Directory + LineEnding;
  if Out_ = '' then Out_ := 'перевірених карток пакетів немає';
  PackagesList := Answer(Out_);
end;

function FilesList(const Path: string): TJSONObject;
var
  Dir: pDir;
  E: pDirent;
  St: Stat;
  Name: AnsiString;
  Out_: string;
  N: LongInt;
  Size: string;
begin
  Dir := fpOpenDir(OsPath(Path));
  if Dir = nil then Exit(Answer('не вдалося відкрити теку', True));
  Out_ := '';
  N := 0;
  repeat
    E := fpReadDir(Dir^);
    if E = nil then Break;
    Name := PAnsiChar(@E^.d_name[0]);
    if (Name = '.') or (Name = '..') then Continue;
    Inc(N);
    if N > MaxText then Break;
    SetCodePage(RawByteString(Name), CP_UTF8, False);
    if (fpLStat(OsPath(Path) + '/' + Name, St) = 0) and fpS_ISDIR(St.st_mode) then
      Out_ := Out_ + string(Name) + '/' + LineEnding
    else
    begin
      Str(Int64(St.st_size), Size);
      Out_ := Out_ + string(Name) + '  ' + Size + LineEnding;
    end;
  until False;
  fpCloseDir(Dir^);
  if Out_ = '' then Out_ := 'тека порожня';
  FilesList := Answer(Out_);
end;

function FilesRead(const Path: string): TJSONObject;
var
  H, N, At: LongInt;
  St: Stat;
  S: RawByteString;
begin
  if (fpStat(OsPath(Path), St) <> 0) or not fpS_ISREG(St.st_mode) then
    Exit(Answer('це не звичайний файл', True));
  if St.st_size > MaxFile then Exit(Answer('файл більший за 256 КіБ', True));
  H := fpOpen(OsPath(Path), O_RDONLY);
  if H < 0 then Exit(Answer('не вдалося відкрити файл', True));
  SetLength(S, St.st_size);
  At := 0;
  while At < Length(S) do
  begin
    N := fpRead(H, S[At + 1], Length(S) - At);
    if N <= 0 then Break;
    Inc(At, N);
  end;
  fpClose(H);
  SetLength(S, At);
  if Pos(#0, S) > 0 then Exit(Answer('двійковий файл', True));
  SetCodePage(S, CP_UTF8, False);
  FilesRead := Answer(string(S));
end;

function FilesWrite(const Path, Text: string): TJSONObject;
var
  H, N, At: LongInt;
  S: AnsiString;
begin
  if SameFile(Path, Protected_) or SameFile(Path, McpAuditPath) then
    Exit(Answer('це права агента або його журнал: їх міняє лише людина', True));
  S := UTF8Encode(UnicodeString(Text));
  if Length(S) > MaxFile then Exit(Answer('text задовгий', True));
  H := fpOpen(OsPath(Path), O_WRONLY or O_CREAT or O_TRUNC, &644);
  if H < 0 then Exit(Answer('не вдалося відкрити файл для запису', True));
  At := 0;
  while At < Length(S) do
  begin
    N := fpWrite(H, S[At + 1], Length(S) - At);
    if N <= 0 then Break;
    Inc(At, N);
  end;
  fpClose(H);
  if At < Length(S) then Exit(Answer('записано не все', True));
  FilesWrite := Answer('записано');
end;

function FilesDelete(const Path: string): TJSONObject;
var
  St: Stat;
  Bad: Boolean;
begin
  if SameFile(Path, Protected_) or SameFile(Path, McpAuditPath) then
    Exit(Answer('це права агента або його журнал: їх міняє лише людина', True));
  if fpLStat(OsPath(Path), St) <> 0 then Exit(Answer('такого шляху нема', True));
  { Лише один файл або порожня тека: дерева агент цим не зносить. }
  if fpS_ISDIR(St.st_mode) then
    Bad := fpRmdir(OsPath(Path)) <> 0
  else
    Bad := fpUnlink(OsPath(Path)) <> 0;
  if Bad then Exit(Answer('не видалено (тека не порожня або нема прав)', True));
  FilesDelete := Answer('видалено');
end;

function Files(const Name: string; Args: TJSONObject): TJSONObject;
var
  Path: string;
begin
  Path := '';
  if Args <> nil then Path := Args.Get('path', '');
  if (Path = '') or (Path[1] <> '/') then Exit(Answer('path має бути повним шляхом', True));
  if Name = 'files.list' then Exit(FilesList(Path));
  if Name = 'files.read' then Exit(FilesRead(Path));
  if Name = 'files.delete' then Exit(FilesDelete(Path));
  Files := FilesWrite(Path, Args.Get('text', ''));
end;

function CallTool(const Name: string; Args: TJSONObject): TJSONObject;
begin
  if Name = 'screen.read' then Exit(ScreenRead);
  if Name = 'windows.list' then Exit(WindowsList);
  if Name = 'screen.text' then Exit(ScreenText);
  if Name = 'actions.list' then Exit(ActionsList);
  if Name = 'packages.list' then Exit(PackagesList);
  if Copy(Name, 1, 6) = 'files.' then
  begin
    if ((Name = 'files.write') or (Name = 'files.delete')) and AccessWindowOpen(CurWm^) then
      Exit(Answer('відкрите вікно "Доступ агентів": поки воно є, керує лише людина', True));
    Exit(Files(Name, Args));
  end;
  if (Name = 'actions.run') or (Name = 'windows.open') or (Name = 'windows.close') or
     (Name = 'windows.move') then
  begin
    if AccessWindowOpen(CurWm^) then
      Exit(Answer('відкрите вікно "Доступ агентів": поки воно є, керує лише людина', True));
    if Name = 'actions.run' then Exit(ActionsRun(Args));
    if Name = 'windows.open' then Exit(WindowOp(3, Args));
    if Name = 'windows.close' then Exit(WindowOp(2, Args));
    Exit(WindowOp(4, Args));
  end;
  if (Name = 'input.pointer') or (Name = 'input.key') then
  begin
    if AccessWindowOpen(CurWm^) then
      Exit(Answer('відкрите вікно "Доступ агентів": поки воно є, керує лише людина', True));
    if Name = 'input.pointer' then Exit(Pointing(Args));
    Exit(Keys(Args));
  end;
  CallTool := nil;
end;

{ ---- сокет ---- }

function MakeAddr(const Path: string; var A: TUnixAddr): Boolean;
var
  P: AnsiString;
begin
  FillChar(A, SizeOf(A), 0);
  P := UTF8Encode(UnicodeString(Path));
  MakeAddr := (P <> '') and (Length(P) < SizeOf(A.Path));
  if not MakeAddr then Exit;
  A.Family := AF_UNIX;
  Move(P[1], A.Path[0], Length(P));
end;

function AgentListen: string;
var
  A: TUnixAddr;
  Path, Dir, State: string;
  St: Stat;
  I: LongInt;
begin
  Path := AgentSocketPath;
  if not MakeAddr(Path, A) then Exit('неприпустимий шлях сокета агента');
  I := Length(Path);
  while (I > 1) and (Path[I] <> '/') do Dec(I);
  Dir := Copy(Path, 1, I - 1);
  fpMkdir(Dir, &700);
  if (fpLStat(Dir, St) <> 0) or not fpS_ISDIR(St.st_mode) or (St.st_uid <> fpGetEUid) or
     ((St.st_mode and &077) <> 0) then
    Exit('каталог сокета агента не приватний: ' + Dir);
  if fpLStat(Path, St) = 0 then
  begin
    if not fpS_ISSOCK(St.st_mode) then Exit('шлях сокета зайнятий: ' + Path);
    fpUnlink(Path);
  end;
  Listener := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if (Listener < 0) or (fpBind(Listener, PSockAddr(@A), SizeOf(A)) <> 0) or
     (fpChmod(Path, &600) <> 0) or (fpListen(Listener, 2) <> 0) then
  begin
    AgentClose;
    Exit('не вдалося відкрити сокет агента');
  end;
  fpSignal(SIGPIPE, SignalHandler(SIG_IGN));

  if McpAuditPath = '' then McpAuditPath := string(fpGetEnv('VY_AUDIT'));
  if McpAuditPath = '' then
  begin
    State := string(fpGetEnv('HOME')) + '/.local';
    fpMkdir(State, &700);
    State := State + '/state';
    fpMkdir(State, &700);
    State := State + '/vyshnia';
    fpMkdir(State, &700);
    McpAuditPath := State + '/agent-audit.jsonl';
  end;
  McpLiveProfile := @AgentProfile;
  McpLiveList := @ListTools;
  McpLiveCall := @CallTool;
  AgentListen := '';
end;

function Readable(Fd: LongInt): Boolean;
var
  P: TPollFd;
begin
  P.fd := Fd;
  P.events := POLLIN;
  P.revents := 0;
  Readable := fpPoll(@P, 1, 0) > 0;
end;

procedure DropClient;
begin
  if Client >= 0 then fpClose(Client);
  Client := -1;
  Input := '';
end;

function SendAll(Fd: LongInt; const S: RawByteString): Boolean;
var
  At, N: LongInt;
  P: TPollFd;
begin
  At := 1;
  while At <= Length(S) do
  begin
    P.fd := Fd;
    P.events := POLLOUT;
    P.revents := 0;
    if fpPoll(@P, 1, 2000) <= 0 then Exit(False);   { клієнт не читає: стіл не чекає вічно }
    N := fpWrite(Fd, S[At], Length(S) - At + 1);
    if N <= 0 then Exit(False);
    Inc(At, N);
  end;
  SendAll := True;
end;

procedure AgentPoll(const Wm: TWm; const F: TFrame);
var
  Buf: array[0..4095] of Byte;
  N, At: LongInt;
  Line, Reply: RawByteString;
begin
  if Listener < 0 then Exit;
  if (Client < 0) and Readable(Listener) then
  begin
    Client := fpAccept(Listener, nil, nil);
    if Client >= 0 then McpSessionInit(Session);
  end;
  if (Client < 0) or (PendingAt < Length(Pending)) then Exit;
  At := Pos(#10, Input);
  if (At = 0) and Readable(Client) then
  begin
    N := fpRead(Client, Buf, SizeOf(Buf));
    if N <= 0 then
    begin
      DropClient;
      Exit;
    end;
    SetLength(Line, N);
    Move(Buf, Line[1], N);
    Input := Input + Line;
    At := Pos(#10, Input);
    if (At = 0) and (Length(Input) > McpMaxMessageBytes) then
    begin
      DropClient;
      Exit;
    end;
  end;
  if At = 0 then Exit;
  Line := Copy(Input, 1, At - 1);
  Delete(Input, 1, At);
  if (Line = '') or (Line = #13) then Exit;
  CurWm := @Wm;
  CurF := @F;
  SetCodePage(Line, CP_UTF8, False);
  Reply := UTF8Encode(UnicodeString(McpHandle(string(Line), Session)));
  if (Reply <> '') and not SendAll(Client, Reply + #10) then DropClient;
end;

procedure AgentClose;
begin
  DropClient;
  if Listener >= 0 then
  begin
    fpClose(Listener);
    fpUnlink(AgentSocketPath);
  end;
  Listener := -1;
  SetLength(Pending, 0);
  PendingAt := 0;
  McpLiveList := nil;
  McpLiveCall := nil;
  McpLiveProfile := nil;
end;

function AgentBridge: LongInt;
var
  A: TUnixAddr;
  P: array[0..1] of TPollFd;
  Buf: array[0..8191] of Byte;
  N, Sock: LongInt;

  function Copy_(From, Target: LongInt): Boolean;
  var
    At, W: LongInt;
  begin
    N := fpRead(From, Buf, SizeOf(Buf));
    if N <= 0 then Exit(False);
    At := 0;
    while At < N do
    begin
      W := fpWrite(Target, Buf[At], N - At);
      if W <= 0 then Exit(False);
      Inc(At, W);
    end;
    Copy_ := True;
  end;

begin
  AgentBridge := 1;
  Sock := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if (Sock < 0) or not MakeAddr(AgentSocketPath, A) or
     (fpConnect(Sock, PSockAddr(@A), SizeOf(A)) <> 0) then
  begin
    WriteLn(StdErr, 'стіл "Вишні" не слухає: запустіть його з --agent (' + AgentSocketPath + ')');
    Exit;
  end;
  P[0].fd := 0; P[0].events := POLLIN;
  P[1].fd := Sock; P[1].events := POLLIN;
  repeat
    P[0].revents := 0;
    P[1].revents := 0;
    if fpPoll(@P[0], 2, -1) < 0 then Break;
    if (P[1].revents <> 0) and not Copy_(Sock, 1) then Break;
    if (P[0].revents <> 0) and not Copy_(0, Sock) then
    begin
      { клієнт закрив вхід: дочитуємо відповіді й виходимо }
      fpShutdown(Sock, 1);
      P[0].fd := -1;
    end;
  until False;
  fpClose(Sock);
  AgentBridge := 0;
end;

{$ENDIF}

end.
