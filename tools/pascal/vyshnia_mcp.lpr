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

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, ssockets, fpjson, jsonparser, base64,
  FPImage, FPReadPNM, FPWritePNG, vy_events, vy_layout;

var
  Port: Word = 4445;
  Qmp: TInetSocket = nil;
  Width: Integer = 0;
  Height: Integer = 0;

function QmpReadLine: string;
var
  C: AnsiChar;
begin
  Result := '';
  repeat
    if Qmp.Read(C, 1) <> 1 then
      raise Exception.Create('QEMU закрив з''єднання');
    if C <> #10 then
      Result := Result + C;
  until C = #10;
end;

{ Відповідь на одну команду; події між ними пропускаються. }
function QmpCall(const Command: string): string;
var
  Line: string;
  Data: TJSONData;
  Done: Boolean;
begin
  Line := Command + #10;
  Qmp.WriteBuffer(Line[1], Length(Line));
  repeat
    Result := QmpReadLine;
    Data := GetJSON(Result);
    try
      Done := False;
      if Data is TJSONObject then
      begin
        if TJSONObject(Data).Find('error') <> nil then
          raise Exception.Create('QMP: ' + TJSONObject(Data).Find('error').AsJSON);
        Done := TJSONObject(Data).Find('return') <> nil;
      end;
    finally
      Data.Free;
    end;
  until Done;
end;

{ QEMU приймає лише одного клієнта QMP, тож з'єднання живе тільки один виклик:
  інакше сервер однієї сесії агента замкнув би решту. Очікування обмежене. }
procedure QmpOpen;
begin
  if Qmp <> nil then
    Exit;
  try
    Qmp := TInetSocket.Create('127.0.0.1', Port);
    Qmp.IOTimeout := 10000;
    QmpReadLine;                                  { привітання }
    QmpCall('{"execute":"qmp_capabilities"}');
  except
    FreeAndNil(Qmp);
    raise Exception.Create('Вишню не знайдено на порту ' + IntToStr(Port) +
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
  Raw: string;
begin
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vyshnia-mcp-' +
    IntToStr(GetProcessID) + '.ppm';
  QmpCall('{"execute":"screendump","arguments":{"filename":"' +
    StringReplace(Path, '\', '/', [rfReplaceAll]) + '"}}');
  Image := TFPMemoryImage.Create(0, 0);
  Reader := TFPReaderPNM.Create;
  Writer := TFPWriterPNG.Create;
  Png := TMemoryStream.Create;
  try
    Image.LoadFromFile(Path, Reader);
    Width := Image.Width;
    Height := Image.Height;
    Writer.WordSized := False;
    Writer.UseAlpha := False;
    Image.SaveToStream(Png, Writer);
    SetString(Raw, PAnsiChar(Png.Memory), Png.Size);
    Result := EncodeStringBase64(Raw);
  finally
    Png.Free;
    Writer.Free;
    Reader.Free;
    Image.Free;
    DeleteFile(Path);
  end;
end;

procedure SendEvents(const Events: string);
begin
  QmpCall('{"execute":"input-send-event","arguments":{"events":[' + Events + ']}}');
end;

procedure MoveTo(X, Y: Integer);
begin
  if (Width < 2) or (Height < 2) then
    ScreenPng;                                    { щоб знати розмір екрана гостя }
  if (X < 0) or (Y < 0) or (X >= Width) or (Y >= Height) then
    raise Exception.CreateFmt('точка %d,%d поза екраном %dx%d', [X, Y, Width, Height]);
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
begin
  Result := LowerCase(Name);
  if (Result = 'return') or (Result = 'enter') then Result := 'ret'
  else if Result = 'escape' then Result := 'esc'
  else if Result = 'space' then Result := 'spc'
  else if Result = 'pageup' then Result := 'pgup'
  else if Result = 'pagedown' then Result := 'pgdn';
  if (Result = '') or (Pos('"', Result) > 0) or (Pos('\', Result) > 0) then
    raise Exception.Create('невідома клавіша: ' + Name);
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
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '+';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := Text;
    SetLength(Codes, Parts.Count);
    for I := 0 to Parts.Count - 1 do
      Codes[I] := KeyCode(Trim(Parts[I]));
    for I := 0 to High(Codes) do
      KeyEvent(Codes[I], True);
    for I := High(Codes) downto 0 do
      KeyEvent(Codes[I], False);
  finally
    Parts.Free;
  end;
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
    Result := Punct[Key - kMinus]
  else
    Result := Chr(Key);
end;

{ Якою клавішею набрати символ (UTF-8). Таблиць тут немає: перебираємо
  клавіші й питаємо ту саму vy_layout, якою Вишня перетворює їх на текст.
  Спершу бажана розкладка, щоб не перемикати без потреби. }
function FindStroke(const Ch: string; Preferred: LongInt; out S: TStroke): Boolean;
var
  Pass, Layout, Sh: LongInt;

  function Try_(Key: LongInt): Boolean;
  begin
    Result := KeyText(Layout, Key, Sh * modShift) = Ch;
    if Result then
    begin
      S.Code := QCodeOf(Key);
      S.Shift := Sh = 1;
      S.Layout := Layout;
    end;
  end;

var
  Key: LongInt;
begin
  Result := True;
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
    Result := False;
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
  Result := Copy(S, P, N);
  Inc(P, N);
end;

{ Увесь текст у клавіші. Невідомий символ - помилка ще до першого натискання,
  щоб у полі не лишалась половина рядка. }
procedure PlanText(const Text: string; Start: LongInt; out Plan: array of TStroke;
  out Count: Integer);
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
      raise Exception.Create('цей символ не набирається з клавіатури: ' + Ch);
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
    raise Exception.Create('текст задовгий');
  SetLength(Plan, Length(Text) + 1);
  PlanText(Text, Start, Plan, Count);
  Cur := Start;
  for I := 0 to Count - 1 do
  begin
    if (Plan[I].Layout >= 0) and (Plan[I].Layout <> Cur) then
    begin
      Chord('alt+shift');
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
  Result := TJSONObject.Create(['type', 'text', 'text', Text]);
end;

procedure AddScreen(Result: TJSONArray);
var
  Png: string;
begin
  Png := ScreenPng;
  Result.Add(TJSONObject.Create(['type', 'image', 'data', Png,
    'mimeType', 'image/png']));
  Result.Add(TextItem(Format('екран %dx%d', [Width, Height])));
end;

{ Стіл обробляє введення не миттєво (під QEMU без прискорення - секунди), тож
  після дії чекаємо, доки два знімки поспіль не збіжаться, але не вічно. }
procedure AddSettledScreen(Result: TJSONArray);
var
  Before, Now_: string;
  Tries: Integer;
begin
  Sleep(400);
  Now_ := ScreenPng;
  Tries := 0;
  repeat
    Before := Now_;
    Sleep(500);
    Now_ := ScreenPng;
    Inc(Tries);
  until (Now_ = Before) or (Tries >= 12);
  Result.Add(TJSONObject.Create(['type', 'image', 'data', Now_,
    'mimeType', 'image/png']));
  Result.Add(TextItem(Format('екран %dx%d', [Width, Height])));
end;

procedure Pointer_(Args: TJSONObject);
var
  Action, Which: string;
  X, Y, ToX, ToY, I: Integer;
begin
  Action := Args.Get('action', 'click');
  Which := Args.Get('button', 'left');
  if (Which <> 'left') and (Which <> 'right') then
    raise Exception.Create('кнопка: left або right');
  if (Action <> 'move') and (Action <> 'click') and (Action <> 'double') and
     (Action <> 'drag') then
    raise Exception.Create('дія: move, click, double або drag');
  X := Args.Get('x', -1);
  Y := Args.Get('y', -1);
  MoveTo(X, Y);
  if Action = 'drag' then
  begin
    ToX := Args.Get('to_x', -1);
    ToY := Args.Get('to_y', -1);
    if (ToX < 0) or (ToY < 0) or (ToX >= Width) or (ToY >= Height) then
      raise Exception.Create('для drag потрібні to_x, to_y у межах екрана');
    Button(Which, True);
    try
      for I := 1 to 4 do                           { щоб стіл побачив рух }
        MoveTo(X + (ToX - X) * I div 4, Y + (ToY - Y) * I div 4);
    finally
      Button(Which, False);
    end;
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
begin
  QmpOpen;
  Result := TJSONArray.Create;
  try
    if Name = 'screen.read' then
    begin
      AddScreen(Result);
      Exit;
    end;
    if Name = 'input.pointer' then
      Pointer_(Args)
    else if Name = 'input.key' then
    begin
      Keys := Args.Get('keys', TJSONArray(nil));
      if Keys = nil then
        raise Exception.Create('потрібен список keys');
      for I := 0 to Keys.Count - 1 do
        Chord(Keys.Strings[I]);
    end
    else if Name = 'input.text' then
    begin
      Current := Args.Get('layout', 'us');
      if (Current <> 'us') and (Current <> 'uk') then
        raise Exception.Create('layout: us або uk - розкладка Вишні зараз');
      TypeText(Args.Get('text', ''), Ord(Current = 'uk'));
    end
    else
      raise Exception.Create('невідомий інструмент: ' + Name);
    Result.Add(TextItem('гаразд'));
    if Args.Get('screen', False) then
    begin
      AddSettledScreen(Result);
    end;
  except
    Result.Free;
    raise;
  end;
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
  try
    Answer.Add(Field, Value);
    WriteLn(Answer.AsJSON);
    Flush(Output);
  finally
    Answer.Free;
  end;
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
    try
      try
        Content := CallTool(Params.Get('name', ''), Args);
      finally
        FreeAndNil(Qmp);
      end;
      Reply(Id, 'result', TJSONObject.Create(['content', Content]));
    except
      on E: Exception do
      begin
        Content := TJSONArray.Create;
        Content.Add(TextItem(E.Message));
        Reply(Id, 'result', TJSONObject.Create(['content', Content, 'isError', True]));
      end;
    end;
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
  Count, P, I, Failed: Integer;
  Ch: string;
  S: TStroke;

  procedure Check(Ok: Boolean; const What: string);
  begin
    if not Ok then
    begin
      Inc(Failed);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Failed := 0;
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
  try
    PlanText('ab№', LayoutUs, Plan, Count);
  except
    on Exception do
      I := 1;
  end;
  Check(I = 1, 'невідомий символ - помилка до набору');

  if Failed > 0 then
    Halt(1);
  WriteLn('VYSHNIA_MCP_SELFTEST=PASS');
end;

var
  Line: string;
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
    if Trim(Line) = '' then
      Continue;
    try
      Data := GetJSON(Line);
      try
        if Data is TJSONObject then
          Handle(TJSONObject(Data));
      finally
        Data.Free;
      end;
    except
      on E: Exception do
        WriteLn(StdErr, 'vyshnia_mcp: ', E.Message);
    end;
  end;
  Qmp.Free;
end.
