{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  MCP-сервер для Вишні, що працює в QEMU: знімок екрана, мишка й клавіші.

  З клієнтом говорить JSON-RPC по рядку на stdin/stdout, з QEMU - через QMP на
  127.0.0.1 (run-qemu.ps1 відкриває порт 4445). Гостя ні про що не питає, тому
  керує тим самим ядром, яке бачить людина, без агента всередині.

    vyshnia_mcp [порт]
    vyshnia_mcp --selftest       перевірка набору тексту без QEMU

  Інструменти: screen.read, input.pointer, input.key, input.text. Перші три
  мають ті самі імена, що й у MCP-сервера Вишні на Linux (vy_mcp_host).
  Будь-яка дія з "screen": true повертає ще й знімок екрана після неї.
}
program vyshnia_mcp;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, sockets, ssockets, fpjson, jsonparser, base64,
  FPImage, FPReadPNM, FPWritePNG, vy_events, vy_layout;

var
  Port: Word = 4445;
  Qmp: TInetSocket = nil;
  Width: Integer = 0;
  Height: Integer = 0;
  Failed: Boolean = False;
  FailureText: string = '';

{ Замість винятків: помилку записуємо сюди, викликач її перевіряє й передає далі. }
procedure Fail(const Text: string);
begin
  Failed := True;
  FailureText := Text;
end;

procedure ClearFail;
begin
  Failed := False;
  FailureText := '';
end;

function QmpReadLine: string;
var
  C: AnsiChar;
  Line: string;
begin
  Line := '';
  QmpReadLine := '';
  repeat
    if Qmp.Read(C, 1) <> 1 then
    begin
      Fail('QEMU закрив з''єднання');
      Exit;
    end;
    if C <> #10 then
      Line := Line + C;
  until C = #10;
  QmpReadLine := Line;
end;

{ Відповідь на одну команду; події між ними пропускаються. }
function QmpCall(const Command: string): string;
var
  Line, Answer, Trimmed: string;
  Data: TJSONData;
  Done: Boolean;
begin
  QmpCall := '';
  Line := Command + #10;
  Qmp.WriteBuffer(Line[1], Length(Line));
  Done := False;
  while not Done do
  begin
    Answer := QmpReadLine;
    if Failed then
      Exit;
    Trimmed := Trim(Answer);
    if (Trimmed = '') or (Trimmed[1] <> '{') then
    begin
      Fail('QMP: не розібрано відповідь: ' + Answer);
      Exit;
    end;
    Data := GetJSON(Answer);
    if Data.InheritsFrom(TJSONObject) then
    begin
      if TJSONObject(Data).Find('error') <> nil then
        Fail('QMP: ' + TJSONObject(Data).Find('error').AsJSON)
      else
        Done := TJSONObject(Data).Find('return') <> nil;
    end;
    Data.Free;
    if Failed then
      Exit;
  end;
  QmpCall := Answer;
end;

{ QEMU приймає лише одного клієнта QMP, тож з'єднання живе тільки один виклик:
  інакше сервер однієї сесії агента замкнув би решту. Очікування обмежене. }
procedure QmpOpen;
var
  Sock: LongInt;
  Addr: TInetSockAddr;
begin
  if Qmp <> nil then
    Exit;
  Sock := fpSocket(AF_INET, SOCK_STREAM, 0);
  if Sock < 0 then
  begin
    Fail('Вишню не знайдено на порту ' + IntToStr(Port) +
      ': запустіть run-qemu.ps1');
    Exit;
  end;
  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(Port);
  Addr.sin_addr.s_addr := htonl($7F000001);            { 127.0.0.1 }
  if fpConnect(Sock, @Addr, SizeOf(Addr)) <> 0 then
  begin
    CloseSocket(Sock);
    Fail('Вишню не знайдено на порту ' + IntToStr(Port) +
      ': запустіть run-qemu.ps1');
    Exit;
  end;
  Qmp := TInetSocket.Create(Sock);
  Qmp.IOTimeout := 10000;
  QmpReadLine;                                  { привітання }
  if not Failed then
    QmpCall('{"execute":"qmp_capabilities"}');
  if Failed then
  begin
    FreeAndNil(Qmp);
    Fail('Вишню не знайдено на порту ' + IntToStr(Port) +
      ': запустіть run-qemu.ps1');
  end;
end;

function ScreenPng: string;
var
  Path: string;
  Image: TFPMemoryImage;
  Reader: TFPReaderPNM;
  Writer: TFPWriterPNG;
  Png: TMemoryStream;
  Raw, Encoded: string;
begin
  ScreenPng := '';
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vyshnia-mcp-' +
    IntToStr(GetProcessID) + '.ppm';
  QmpCall('{"execute":"screendump","arguments":{"filename":"' +
    StringReplace(Path, '\', '/', [rfReplaceAll]) + '"}}');
  if Failed then
    Exit;
  Image := TFPMemoryImage.Create(0, 0);
  Reader := TFPReaderPNM.Create;
  Writer := TFPWriterPNG.Create;
  Png := TMemoryStream.Create;
  if not FileExists(Path) then
  begin
    Png.Free;
    Writer.Free;
    Reader.Free;
    Image.Free;
    Fail('не вдалося зберегти знімок екрана: ' + Path);
    Exit;
  end;
  Image.LoadFromFile(Path, Reader);
  Width := Image.Width;
  Height := Image.Height;
  Writer.WordSized := False;
  Writer.UseAlpha := False;
  Image.SaveToStream(Png, Writer);
  SetString(Raw, PAnsiChar(Png.Memory), Png.Size);
  Encoded := EncodeStringBase64(Raw);
  Png.Free;
  Writer.Free;
  Reader.Free;
  Image.Free;
  DeleteFile(Path);
  ScreenPng := Encoded;
end;

procedure SendEvents(const Events: string);
begin
  if Failed then
    Exit;
  QmpCall('{"execute":"input-send-event","arguments":{"events":[' + Events + ']}}');
end;

procedure MoveTo(X, Y: Integer);
begin
  if Failed then
    Exit;
  if (Width < 2) or (Height < 2) then
  begin
    ScreenPng;                                    { щоб знати розмір екрана гостя }
    if Failed then
      Exit;
  end;
  if (X < 0) or (Y < 0) or (X >= Width) or (Y >= Height) then
  begin
    Fail(Format('точка %d,%d поза екраном %dx%d', [X, Y, Width, Height]));
    Exit;
  end;
  SendEvents(Format(
    '{"type":"abs","data":{"axis":"x","value":%d}},' +
    '{"type":"abs","data":{"axis":"y","value":%d}}',
    [(X * 32767) div (Width - 1), (Y * 32767) div (Height - 1)]));
  Sleep(150);
end;

procedure Button(const Which: string; Down: Boolean);
const
  Text: array[Boolean] of string = ('false', 'true');
begin
  SendEvents('{"type":"btn","data":{"button":"' + Which + '","down":' +
    Text[Down] + '}}');
  Sleep(80);
end;

function KeyCode(const Name: string): string;
var
  Code: string;
begin
  KeyCode := '';
  Code := LowerCase(Name);
  if (Code = 'return') or (Code = 'enter') then Code := 'ret'
  else if Code = 'escape' then Code := 'esc'
  else if Code = 'space' then Code := 'spc'
  else if Code = 'pageup' then Code := 'pgup'
  else if Code = 'pagedown' then Code := 'pgdn';
  if (Code = '') or (Pos('"', Code) > 0) or (Pos('\', Code) > 0) then
  begin
    Fail('невідома клавіша: ' + Name);
    Exit;
  end;
  KeyCode := Code;
end;

procedure KeyEvent(const Code: string; Down: Boolean);
const
  Text: array[Boolean] of string = ('false', 'true');
begin
  SendEvents('{"type":"key","data":{"down":' + Text[Down] +
    ',"key":{"type":"qcode","data":"' + Code + '"}}}');
  Sleep(40);
end;

{ "ctrl+w": натиснути зліва направо, відпустити навпаки. }
procedure Chord(const Text: string);
var
  Parts: TStringList;
  Codes: array of string;
  I: Integer;
begin
  if Failed then
    Exit;
  Parts := TStringList.Create;
  Parts.Delimiter := '+';
  Parts.StrictDelimiter := True;
  Parts.DelimitedText := Text;
  SetLength(Codes, Parts.Count);
  for I := 0 to Parts.Count - 1 do
  begin
    Codes[I] := KeyCode(Trim(Parts[I]));
    if Failed then
    begin
      Parts.Free;
      Exit;
    end;
  end;
  for I := 0 to High(Codes) do
    KeyEvent(Codes[I], True);
  for I := High(Codes) downto 0 do
    KeyEvent(Codes[I], False);
  Parts.Free;
end;

{ ---- набір тексту ---- }

type
  TStroke = record
    Code: string;        { qcode клавіші }
    Shift: Boolean;
    Layout: LongInt;     { розкладка, у якій клавіша дає цей символ; -1 - у будь-якій }
  end;

{ Ім'я клавіші QEMU за ідентифікатором клавіші Вишні. }
function QCodeOf(Key: LongInt): string;
const
  Punct: array[0..10] of string = ('minus', 'equal', 'bracket_left',
    'bracket_right', 'semicolon', 'apostrophe', 'grave_accent', 'backslash',
    'comma', 'dot', 'slash');
begin
  if (Key >= kMinus) and (Key <= kSlash) then
    QCodeOf := Punct[Key - kMinus]
  else
    QCodeOf := Chr(Key);
end;

{ Якою клавішею набрати символ (UTF-8). Таблиць тут немає: перебираємо
  клавіші й питаємо ту саму vy_layout, якою Вишня перетворює їх на текст.
  Спершу бажана розкладка, щоб не перемикати без потреби. }
function FindStroke(const Ch: string; Preferred: LongInt; var S: TStroke): Boolean;
var
  Pass, Layout, Sh, Key: LongInt;

  function Try_(Key: LongInt): Boolean;
  begin
    Try_ := KeyText(Layout, Key, Sh * modShift) = Ch;
    if Try_ then
    begin
      S.Code := QCodeOf(Key);
      S.Shift := Sh = 1;
      S.Layout := Layout;
    end;
  end;

begin
  FindStroke := True;
  S.Code := '';
  S.Shift := False;
  S.Layout := -1;
  if Ch = ' ' then S.Code := 'spc'
  else if Ch = #10 then S.Code := 'ret'
  else if Ch = #9 then S.Code := 'tab'
  else
  begin
    for Pass := 0 to LayoutCount - 1 do
    begin
      Layout := (Preferred + Pass) mod LayoutCount;
      for Sh := 0 to 1 do
      begin
        for Key := Ord('a') to Ord('z') do
          if Try_(Key) then Exit;
        for Key := Ord('0') to Ord('9') do
          if Try_(Key) then Exit;
        for Key := kMinus to kSlash do
          if Try_(Key) then Exit;
      end;
    end;
    FindStroke := False;
  end;
end;

{ Один символ UTF-8 з позиції P; P пересувається за нього. }
function NextChar(const S: string; var P: Integer): string;
var
  N: Integer;
begin
  case Byte(S[P]) of
    $C0..$DF: N := 2;
    $E0..$EF: N := 3;
    $F0..$F7: N := 4;
  else
    N := 1;
  end;
  NextChar := Copy(S, P, N);
  Inc(P, N);
end;

{ Увесь текст у клавіші. Невідомий символ - помилка ще до першого натискання,
  щоб у полі не лишалась половина рядка. }
procedure PlanText(const Text: string; Start: LongInt; var Plan: array of TStroke;
  var Count: Integer);
var
  P, Cur: Integer;
  Ch: string;
begin
  P := 1;
  Cur := Start;
  Count := 0;
  while P <= Length(Text) do
  begin
    Ch := NextChar(Text, P);
    if Ch = #13 then
      Continue;
    if not FindStroke(Ch, Cur, Plan[Count]) then
    begin
      Fail('цей символ не набирається з клавіатури: ' + Ch);
      Exit;
    end;
    if Plan[Count].Layout >= 0 then
      Cur := Plan[Count].Layout;
    Inc(Count);
  end;
end;

const
  MaxText = 500;

procedure TypeText(const Text: string; Start: LongInt);
var
  Plan: array of TStroke;
  Count, I: Integer;
  Cur: LongInt;
begin
  if Length(Text) > MaxText * 4 then
  begin
    Fail('текст задовгий');
    Exit;
  end;
  SetLength(Plan, Length(Text) + 1);
  PlanText(Text, Start, Plan, Count);
  if Failed then
    Exit;
  Cur := Start;
  for I := 0 to Count - 1 do
  begin
    if (Plan[I].Layout >= 0) and (Plan[I].Layout <> Cur) then
    begin
      Chord('alt+shift');
      if Failed then
        Exit;
      Cur := Plan[I].Layout;
    end;
    if Plan[I].Shift then
      KeyEvent('shift', True);
    KeyEvent(Plan[I].Code, True);
    KeyEvent(Plan[I].Code, False);
    if Plan[I].Shift then
      KeyEvent('shift', False);
  end;
  if Cur <> Start then
    Chord('alt+shift');                            { розкладка, якою була }
end;

function TextItem(const Text: string): TJSONObject;
begin
  TextItem := TJSONObject.Create(['type', 'text', 'text', Text]);
end;

procedure AddScreen(Content: TJSONArray);
var
  Png: string;
begin
  if Failed then
    Exit;
  Png := ScreenPng;
  if Failed then
    Exit;
  Content.Add(TJSONObject.Create(['type', 'image', 'data', Png,
    'mimeType', 'image/png']));
  Content.Add(TextItem(Format('екран %dx%d', [Width, Height])));
end;

{ Стіл обробляє введення не миттєво (під QEMU без прискорення - секунди), тож
  після дії чекаємо, доки два знімки поспіль не збіжаться, але не вічно. }
procedure AddSettledScreen(Content: TJSONArray);
var
  Before, Now_: string;
  Tries: Integer;
begin
  if Failed then
    Exit;
  Sleep(400);
  Now_ := ScreenPng;
  if Failed then
    Exit;
  Tries := 0;
  repeat
    Before := Now_;
    Sleep(500);
    Now_ := ScreenPng;
    if Failed then
      Exit;
    Inc(Tries);
  until (Now_ = Before) or (Tries >= 12);
  Content.Add(TJSONObject.Create(['type', 'image', 'data', Now_,
    'mimeType', 'image/png']));
  Content.Add(TextItem(Format('екран %dx%d', [Width, Height])));
end;

procedure Pointer_(Args: TJSONObject);
var
  Action, Which: string;
  X, Y, ToX, ToY, I: Integer;
begin
  Action := Args.Get('action', 'click');
  Which := Args.Get('button', 'left');
  if (Which <> 'left') and (Which <> 'right') then
  begin
    Fail('кнопка: left або right');
    Exit;
  end;
  if (Action <> 'move') and (Action <> 'click') and (Action <> 'double') and
     (Action <> 'drag') then
  begin
    Fail('дія: move, click, double або drag');
    Exit;
  end;
  X := Args.Get('x', -1);
  Y := Args.Get('y', -1);
  MoveTo(X, Y);
  if Failed then
    Exit;
  if Action = 'drag' then
  begin
    ToX := Args.Get('to_x', -1);
    ToY := Args.Get('to_y', -1);
    if (ToX < 0) or (ToY < 0) or (ToX >= Width) or (ToY >= Height) then
    begin
      Fail('для drag потрібні to_x, to_y у межах екрана');
      Exit;
    end;
    Button(Which, True);
    for I := 1 to 4 do                           { щоб стіл побачив рух }
    begin
      MoveTo(X + (ToX - X) * I div 4, Y + (ToY - Y) * I div 4);
      if Failed then
        Break;
    end;
    Button(Which, False);
  end
  else if Action <> 'move' then
  begin
    Button(Which, True);
    Button(Which, False);
    if Action = 'double' then
    begin
      Button(Which, True);
      Button(Which, False);
    end;
  end;
end;

function CallTool(const Name: string; Args: TJSONObject): TJSONArray;
var
  Keys: TJSONArray;
  I: Integer;
  Current: string;
  Content: TJSONArray;
begin
  CallTool := nil;
  QmpOpen;
  if Failed then
    Exit;
  Content := TJSONArray.Create;
  if Name = 'screen.read' then
  begin
    AddScreen(Content);
    if Failed then
    begin
      Content.Free;
      Exit;
    end;
    CallTool := Content;
    Exit;
  end;
  if Name = 'input.pointer' then
    Pointer_(Args)
  else if Name = 'input.key' then
  begin
    Keys := Args.Get('keys', TJSONArray(nil));
    if Keys = nil then
      Fail('потрібен список keys')
    else
      for I := 0 to Keys.Count - 1 do
      begin
        Chord(Keys.Strings[I]);
        if Failed then
          Break;
      end;
  end
  else if Name = 'input.text' then
  begin
    Current := Args.Get('layout', 'us');
    if (Current <> 'us') and (Current <> 'uk') then
      Fail('layout: us або uk - розкладка Вишні зараз')
    else
      TypeText(Args.Get('text', ''), Ord(Current = 'uk'));
  end
  else
    Fail('невідомий інструмент: ' + Name);

  if Failed then
  begin
    Content.Free;
    Exit;
  end;
  Content.Add(TextItem('гаразд'));
  if Args.Get('screen', False) then
  begin
    AddSettledScreen(Content);
    if Failed then
    begin
      Content.Free;
      Exit;
    end;
  end;
  CallTool := Content;
end;

const
  ScreenProp =
    '"screen":{"type":"boolean","description":"повернути знімок після дії"}';
  ToolList =
    '[{"name":"screen.read","description":"Знімок екрана Вишні (PNG)",' +
    '"inputSchema":{"type":"object","properties":{}}},' +
    '{"name":"input.pointer","description":"Мишка в точках екрана: move, ' +
    'click, double, drag (з x,y до to_x,to_y)",' +
    '"inputSchema":{"type":"object","properties":{"action":{"type":"string",' +
    '"enum":["move","click","double","drag"]},"button":{"type":"string",' +
    '"enum":["left","right"]},"x":{"type":"integer"},"y":{"type":"integer"},' +
    '"to_x":{"type":"integer"},"to_y":{"type":"integer"},' + ScreenProp + '},' +
    '"required":["x","y"]}},' +
    '{"name":"input.key","description":"Клавіші по черзі: ret, esc, down, a, ctrl+w",' +
    '"inputSchema":{"type":"object","properties":{"keys":{"type":"array",' +
    '"items":{"type":"string"}},' + ScreenProp + '},"required":["keys"]}},' +
    '{"name":"input.text","description":"Набрати рядок клавішами (латиниця й ' +
    'українська; Alt+Shift перемикає сервер і повертає назад)",' +
    '"inputSchema":{"type":"object","properties":{"text":{"type":"string"},' +
    '"layout":{"type":"string","enum":["us","uk"],"description":"розкладка ' +
    'Вишні зараз, типово us"},' + ScreenProp + '},"required":["text"]}}]';

procedure Reply(Id: TJSONData; const Field: string; Value: TJSONData);
var
  Answer: TJSONObject;
begin
  Answer := TJSONObject.Create(['jsonrpc', '2.0', 'id', Id.Clone]);
  Answer.Add(Field, Value);
  WriteLn(Answer.AsJSON);
  Flush(Output);
  Answer.Free;
end;

procedure Handle(Request: TJSONObject);
var
  Id: TJSONData;
  Method: string;
  Params, Args: TJSONObject;
  Content: TJSONArray;
begin
  Id := Request.Find('id');
  if Id = nil then
    Exit;                                         { сповіщення }
  Method := Request.Get('method', '');
  Params := Request.Get('params', TJSONObject(nil));
  if Method = 'initialize' then
    Reply(Id, 'result', GetJSON('{"protocolVersion":"2025-11-25",' +
      '"capabilities":{"tools":{}},"serverInfo":{"name":"vyshnia-qemu","version":"0.2"}}'))
  else if Method = 'ping' then
    Reply(Id, 'result', TJSONObject.Create)
  else if Method = 'tools/list' then
    Reply(Id, 'result', TJSONObject.Create(['tools', GetJSON(ToolList)]))
  else if (Method = 'tools/call') and (Params <> nil) then
  begin
    Args := Params.Get('arguments', TJSONObject(nil));
    if Args = nil then
    begin
      Args := TJSONObject.Create;
      Params.Delete('arguments');
      Params.Add('arguments', Args);
    end;
    ClearFail;
    Content := CallTool(Params.Get('name', ''), Args);
    FreeAndNil(Qmp);
    if Failed then
    begin
      if Content <> nil then
        Content.Free;
      Content := TJSONArray.Create;
      Content.Add(TextItem(FailureText));
      Reply(Id, 'result', TJSONObject.Create(['content', Content, 'isError', True]));
      ClearFail;
    end
    else
      Reply(Id, 'result', TJSONObject.Create(['content', Content]));
  end
  else
    Reply(Id, 'error', TJSONObject.Create(['code', -32601, 'message', 'невідомий метод']));
end;

{ Без QEMU: кожен символ обох розкладок має знайтися клавішею, і ця клавіша
  у вибраній розкладці мусить друкувати саме його. }
procedure SelfTest;
const
  Sample = 'Привіт, Вишне! ҐґЄєІіЇї '' ~ Hello [x] {y} <z> 0123456789 №';
var
  Plan: array[0..199] of TStroke;
  Count, P, I, Failures: Integer;
  Ch: string;
  S: TStroke;

  procedure Check(Ok: Boolean; const What: string);
  begin
    if not Ok then
    begin
      Inc(Failures);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Failures := 0;
  P := 1;
  while P <= Length(Sample) do
  begin
    Ch := NextChar(Sample, P);
    if Ch = '№' then                                { такої клавіші немає }
      Check(not FindStroke(Ch, LayoutUs, S), 'неіснуючий символ знайдено')
    else
      Check(FindStroke(Ch, LayoutUs, S), 'немає клавіші для ' + Ch);
  end;

  PlanText('аb', LayoutUs, Plan, Count);
  Check((Count = 2) and (Plan[0].Code = 'f') and (Plan[0].Layout = LayoutUk),
    '"а" - клавіша f в УКР');
  Check((Plan[1].Code = 'b') and (Plan[1].Layout = LayoutUs), '"b" - у США');
  PlanText('1.', LayoutUk, Plan, Count);
  Check((Plan[0].Layout = LayoutUk) and (Plan[1].Layout = LayoutUk),
    'спільні символи не перемикають розкладку');
  PlanText('Є', LayoutUk, Plan, Count);
  Check((Plan[0].Code = 'apostrophe') and Plan[0].Shift, '"Є" - Shift і апостроф');
  I := 0;
  ClearFail;
  PlanText('ab№', LayoutUs, Plan, Count);
  if Failed then
    I := 1;
  ClearFail;
  Check(I = 1, 'невідомий символ - помилка до набору');

  if Failures > 0 then
    Halt(1);
  WriteLn('VYSHNIA_MCP_SELFTEST=PASS');
end;

var
  Line, Trimmed: string;
  Data: TJSONData;
begin
  if ParamStr(1) = '--selftest' then
  begin
    SelfTest;
    Exit;
  end;
  if ParamCount >= 1 then
    Port := StrToIntDef(ParamStr(1), Port);
  SetMultiByteConversionCodePage(CP_UTF8);
  SetTextCodePage(Input, CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  while not Eof(Input) do
  begin
    ReadLn(Line);
    Trimmed := Trim(Line);
    if Trimmed = '' then
      Continue;
    if not (Trimmed[1] in ['{', '[']) then
    begin
      WriteLn(StdErr, 'vyshnia_mcp: ', 'рядок не є JSON: ', Trimmed);
      Continue;
    end;
    Data := GetJSON(Line);
    if Data.InheritsFrom(TJSONObject) then
      Handle(TJSONObject(Data));
    Data.Free;
  end;
  Qmp.Free;
end.
