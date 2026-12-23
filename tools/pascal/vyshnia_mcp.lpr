{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  MCP-сервер для Вишні, що працює в QEMU: знімок екрана, мишка й клавіші.

  З клієнтом говорить JSON-RPC по рядку на stdin/stdout, з QEMU - через QMP на
  127.0.0.1 (run-qemu.ps1 відкриває порт 4445). Гостя ні про що не питає, тому
  керує тим самим ядром, яке бачить людина, без агента всередині.

    vyshnia_mcp [порт]

  Інструменти: screen.read, input.pointer, input.key. Імена ті самі, що й у
  MCP-сервера Вишні на Linux (vy_mcp_host).
}
program vyshnia_mcp;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, ssockets, fpjson, jsonparser, base64,
  FPImage, FPReadPNM, FPWritePNG;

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

procedure Button(Down: Boolean);
const
  Text: array[Boolean] of string = ('false', 'true');
begin
  SendEvents('{"type":"btn","data":{"button":"left","down":' + Text[Down] + '}}');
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

function TextItem(const Text: string): TJSONObject;
begin
  Result := TJSONObject.Create(['type', 'text', 'text', Text]);
end;

function CallTool(const Name: string; Args: TJSONObject): TJSONArray;
var
  Action: string;
  Keys: TJSONArray;
  I: Integer;
  Png: string;
begin
  QmpOpen;
  Result := TJSONArray.Create;
  try
    if Name = 'screen.read' then
    begin
      Png := ScreenPng;
      Result.Add(TJSONObject.Create(['type', 'image', 'data', Png,
        'mimeType', 'image/png']));
      Result.Add(TextItem(Format('екран %dx%d', [Width, Height])));
    end
    else if Name = 'input.pointer' then
    begin
      Action := Args.Get('action', 'click');
      if (Action <> 'move') and (Action <> 'click') and (Action <> 'double') then
        raise Exception.Create('дія: move, click або double');
      MoveTo(Args.Get('x', -1), Args.Get('y', -1));
      if Action <> 'move' then
      begin
        Button(True);
        Button(False);
      end;
      if Action = 'double' then
      begin
        Button(True);
        Button(False);
      end;
      Result.Add(TextItem('гаразд'));
    end
    else if Name = 'input.key' then
    begin
      Keys := Args.Get('keys', TJSONArray(nil));
      if Keys = nil then
        raise Exception.Create('потрібен список keys');
      for I := 0 to Keys.Count - 1 do
        Chord(Keys.Strings[I]);
      Result.Add(TextItem('гаразд'));
    end
    else
      raise Exception.Create('невідомий інструмент: ' + Name);
  except
    Result.Free;
    raise;
  end;
end;

const
  ToolList =
    '[{"name":"screen.read","description":"Знімок екрана Вишні (PNG)",' +
    '"inputSchema":{"type":"object","properties":{}}},' +
    '{"name":"input.pointer","description":"Мишка в точках екрана: move, click, double",' +
    '"inputSchema":{"type":"object","properties":{"action":{"type":"string",' +
    '"enum":["move","click","double"]},"x":{"type":"integer"},"y":{"type":"integer"}},' +
    '"required":["x","y"]}},' +
    '{"name":"input.key","description":"Клавіші по черзі: ret, esc, down, a, ctrl+w",' +
    '"inputSchema":{"type":"object","properties":{"keys":{"type":"array",' +
    '"items":{"type":"string"}}},"required":["keys"]}}]';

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
      '"capabilities":{"tools":{}},"serverInfo":{"name":"vyshnia-qemu","version":"0.1"}}'))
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

var
  Line: string;
  Data: TJSONData;
begin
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
