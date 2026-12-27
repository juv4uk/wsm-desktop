{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_agent_selftest;

{ Агент на живому столі: сокет, кадр, події, захист прав і вимикач. Стіл замінено
  порожнім TWm і кадром: цикл vy_run тут відтворюють AgentPoll та AgentPop. }

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring, BaseUnix, Sockets,{$ENDIF}
  SysUtils, vy_frame, vy_wm, vy_events, vy_access, vy_mcp_host, vy_agent_host;

var
  Failed: LongInt = 0;

procedure Check(Ok: Boolean; const Name: string);
begin
  if Ok then WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failed);
  end;
end;

{$IFDEF LINUX}
type
  TUnixAddr = record
    Family: Word;
    Path: array[0..107] of AnsiChar;
  end;

var
  Wm: TWm;
  F: TFrame;
  Sock, Id: LongInt;

function Rpc(const Method, Params: string): string;
var
  S: RawByteString;
  Buf: array[0..65535] of Byte;
  Part: RawByteString;
  N, Turn: LongInt;
  P: TPollFd;
begin
  Inc(Id);
  S := UTF8Encode(UnicodeString('{"jsonrpc":"2.0","id":' + IntToStr(Id) +
    ',"method":"' + Method + '","params":' + Params + '}' + #10));
  fpWrite(Sock, S[1], Length(S));
  Result := '';
  for Turn := 1 to 200 do
  begin
    AgentPoll(Wm, F);
    P.fd := Sock;
    P.events := POLLIN;
    P.revents := 0;
    if fpPoll(@P, 1, 5) <= 0 then Continue;
    N := fpRead(Sock, Buf, SizeOf(Buf));
    if N <= 0 then Break;
    SetString(Part, PAnsiChar(@Buf[0]), N);
    Result := Result + string(Part);
    if Pos(#10, Result) > 0 then Break;
  end;
end;

{ Як Claude Code: після initialize кладе в _meta лише своє. }
function Call(const Name, Args: string): string;
begin
  Result := Rpc('tools/call', '{"name":"' + Name + '","arguments":' + Args +
    ',"_meta":{"progressToken":1}}');
end;

function Drain: LongInt;
var
  E: TEvent;
begin
  Result := 0;
  while AgentPop(Wm, E) do Inc(Result);
end;

procedure Run;
var
  A: TUnixAddr;
  Path: AnsiString;
  Dir, R: string;
  E: TEvent;
begin
  Dir := GetTempDir + 'vy-agent-' + IntToStr(GetProcessID);
  fpMkdir(AnsiString(Dir), &700);
  McpAuditPath := Dir + '/audit.jsonl';
  AccessFull(AgentProfile);
  Check(AgentListen = '', 'сокет відкрито');

  Path := UTF8Encode(UnicodeString(AgentSocketPath));
  Sock := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  FillChar(A, SizeOf(A), 0);
  A.Family := AF_UNIX;
  Move(Path[1], A.Path[0], Length(Path));
  Check(fpConnect(Sock, PSockAddr(@A), SizeOf(A)) = 0, 'клієнт під''єднався');

  FrameInit(F, 320, 200);
  Wm.Count := 0;
  Wm.AccessId := 0;
  Rpc('initialize', '{"protocolVersion":"2025-11-25","capabilities":{},' +
    '"clientInfo":{"name":"t","version":"1"}}');
  Check(Pos('input.pointer', Rpc('tools/list', '{}')) > 0, 'інструменти видно');
  Check(Pos('image/png', Call('screen.read', '{}')) > 0, 'кадр віддано');

  R := Call('input.pointer', '{"action":"click","x":10,"y":20}');
  Check(Pos('"isError" : false', R) > 0, 'клацання прийнято');
  Check(AgentPop(Wm, E) and (E.Kind = evMouseMove) and (E.X = 10) and (E.Y = 20), 'спершу рух');
  Check(Drain = 2, 'далі натискання й відпускання');

  Call('input.key', '{"text":"Ab\n"}');
  Check(AgentPop(Wm, E) and (E.Key = Ord('a')) and (E.Mods = modShift), 'велика літера це shift');
  Check(Drain = 2, 'решта тексту');

  { Вікно "Доступ агентів": агент не міняє власні права. }
  Call('input.key', '{"keys":["enter","enter"]}');
  Wm.AccessId := 7;
  Wm.Count := 1;
  Wm.Win[0].Id := 7;
  Check(Drain = 0, 'вікно прав: черга відкинута');
  Check(Pos('лише людина', Call('input.key', '{"keys":["enter"]}')) > 0, 'вікно прав: відмова');
  Wm.AccessId := 0;
  Wm.Count := 0;

  Check(Pos('app=-1 id=files', Call('actions.list', '{}')) > 0, 'системні дії видно');
  Check(Pos('"isError" : true', Call('actions.run', '{"app":-1,"id":"nope"}')) > 0, 'невідома дія');

  Call('files.write', '{"path":"' + Dir + '/проба.txt","text":"ґєії"}');
  Check(Pos('ґєії', Call('files.read', '{"path":"' + Dir + '/проба.txt"}')) > 0, 'файл туди й назад');
  Check(Pos('проба.txt', Call('files.list', '{"path":"' + Dir + '"}')) > 0, 'тека видно');
  AgentProtect(Dir + '/проба.txt');
  Check(Pos('лише людина', Call('files.write', '{"path":"' + Dir + '/./проба.txt","text":"x"}')) > 0,
    'права агент не переписує');
  Check(Pos('лише людина', Call('files.delete', '{"path":"' + Dir + '/проба.txt"}')) > 0,
    'і не видаляє');
  AgentProtect('');
  Call('files.delete', '{"path":"' + Dir + '/проба.txt"}');
  Check(Pos('"isError" : true', Call('files.read', '{"path":"' + Dir + '/проба.txt"}')) > 0, 'видалено');

  AccessStop(AgentProfile, True, asGui);
  Check(Pos('agent_stopped', Call('screen.read', '{}')) > 0, 'вимикач діє одразу');
  AccessStop(AgentProfile, False, asGui);
  AgentProfile.Level[arInput] := alNone;
  Check(Pos('access_denied', Call('input.key', '{"keys":["enter"]}')) > 0, 'заборона вводу');
  Check(Drain = 0, 'заборонене не виконується');

  fpClose(Sock);
  AgentClose;
  Check(not FileExists(AgentSocketPath), 'сокет прибрано');
  DeleteFile(McpAuditPath);
  RemoveDir(Dir);
end;
{$ENDIF}

var
  Png: RawByteString;
  Small: TFrame;

begin
  FrameInit(Small, 9, 2);
  Png := FramePng(Small);
  Check((Length(Png) > 40) and (Copy(Png, 2, 3) = 'PNG'), 'PNG зібрано');
  {$IFDEF LINUX}
  Run;
  {$ENDIF}
  if Failed > 0 then Halt(1);
  WriteLn('vy_agent: усе пройдено');
end.
