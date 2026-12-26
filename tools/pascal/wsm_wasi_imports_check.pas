{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Strict WebAssembly Core Module / WASI Preview 1 import checker. }
program wsm_wasi_imports_check;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser;

type
  TByteArray = array of Byte;
  TByteReader = record
    Data: TByteArray;
    Pos: SizeInt;
    Limit: SizeInt;
  end;

const
  WasmMagic: array[0..3] of Byte = ($00, $61, $73, $6D);
  CoreVersion: array[0..3] of Byte = ($01, $00, $00, $00);

procedure Fail(const MessageText: string);
begin
  raise Exception.Create(MessageText);
end;

procedure InitReader(var Reader: TByteReader; const Data: TByteArray;
  StartAt, EndAt: SizeInt);
begin
  Reader.Data := Data;
  Reader.Pos := StartAt;
  Reader.Limit := EndAt;
end;

function Remaining(const Reader: TByteReader): SizeInt;
begin
  Result := Reader.Limit - Reader.Pos;
end;

function ReadByte(var Reader: TByteReader; const What: string): Byte;
begin
  if (Reader.Pos < 0) or (Reader.Pos >= Reader.Limit) then
    Fail('truncated ' + What);
  Result := Reader.Data[Reader.Pos];
  Inc(Reader.Pos);
end;

function ReadU32(var Reader: TByteReader; const What: string): Cardinal;
var
  I, Shift: LongInt;
  B: Byte;
begin
  Result := 0;
  Shift := 0;
  for I := 0 to 4 do
  begin
    B := ReadByte(Reader, What);
    if (I = 4) and ((B and $70) <> 0) then
      Fail(What + ' overflows u32');
    Result := Result or (Cardinal(B and $7F) shl Shift);
    if (B and $80) = 0 then
      Exit;
    if I = 4 then
      Fail(What + ' exceeds five bytes');
    Inc(Shift, 7);
  end;
end;

function IsUtf8Continuation(B: Byte): Boolean;
begin
  Result := (B and $C0) = $80;
end;

procedure ValidateUtf8(const Value: RawByteString; const What: string);
var
  I, N: SizeInt;
  B1, B2, B3, B4: Byte;
begin
  I := 1;
  while I <= Length(Value) do
  begin
    B1 := Ord(Value[I]);
    if B1 <= $7F then
    begin
      Inc(I);
      Continue;
    end;

    if (B1 >= $C2) and (B1 <= $DF) then
    begin
      N := 2;
      if I + 1 > Length(Value) then
        Fail('invalid UTF-8 in ' + What);
      B2 := Ord(Value[I + 1]);
      if not IsUtf8Continuation(B2) then
        Fail('invalid UTF-8 in ' + What);
    end
    else if (B1 >= $E0) and (B1 <= $EF) then
    begin
      N := 3;
      if I + 2 > Length(Value) then
        Fail('invalid UTF-8 in ' + What);
      B2 := Ord(Value[I + 1]);
      B3 := Ord(Value[I + 2]);
      if not IsUtf8Continuation(B2) or not IsUtf8Continuation(B3) then
        Fail('invalid UTF-8 in ' + What);
      if (B1 = $E0) and (B2 < $A0) then
        Fail('overlong UTF-8 in ' + What);
      if (B1 = $ED) and (B2 >= $A0) then
        Fail('UTF-8 surrogate in ' + What);
    end
    else if (B1 >= $F0) and (B1 <= $F4) then
    begin
      N := 4;
      if I + 3 > Length(Value) then
        Fail('invalid UTF-8 in ' + What);
      B2 := Ord(Value[I + 1]);
      B3 := Ord(Value[I + 2]);
      B4 := Ord(Value[I + 3]);
      if not IsUtf8Continuation(B2) or
         not IsUtf8Continuation(B3) or
         not IsUtf8Continuation(B4) then
        Fail('invalid UTF-8 in ' + What);
      if (B1 = $F0) and (B2 < $90) then
        Fail('overlong UTF-8 in ' + What);
      if (B1 = $F4) and (B2 > $8F) then
        Fail('UTF-8 code point above U+10FFFF in ' + What);
    end
    else
      Fail('invalid UTF-8 leading byte in ' + What);

    Inc(I, N);
  end;
end;

function ReadName(var Reader: TByteReader; const What: string): RawByteString;
var
  ByteLength, I: SizeInt;
begin
  ByteLength := ReadU32(Reader, What + ' length');
  if ByteLength > Remaining(Reader) then
    Fail('truncated ' + What);
  SetLength(Result, ByteLength);
  for I := 1 to ByteLength do
    Result[I] := AnsiChar(ReadByte(Reader, What));
  ValidateUtf8(Result, What);
end;

procedure ReadLimits(var Reader: TByteReader; const What: string);
var
  Flags, Minimum, Maximum: Cardinal;
begin
  Flags := ReadU32(Reader, What + ' limits flags');
  if (Flags <> 0) and (Flags <> 1) then
    Fail('invalid limits flags in ' + What);
  Minimum := ReadU32(Reader, What + ' minimum');
  if Flags = 1 then
  begin
    Maximum := ReadU32(Reader, What + ' maximum');
    if Maximum < Minimum then
      Fail('maximum is smaller than minimum in ' + What);
  end;
end;

procedure ReadImportDescriptor(var Reader: TByteReader; Kind: Byte;
  const ModuleName, FieldName: RawByteString);
var
  ElementType, ValueType, Mutability: Byte;
  LabelText: string;
begin
  LabelText := string(ModuleName) + '.' + string(FieldName);
  case Kind of
    $00:
      ReadU32(Reader, LabelText + ' type index');
    $01:
      begin
        ElementType := ReadByte(Reader, LabelText + ' table element type');
        if (ElementType <> $70) and (ElementType <> $6F) then
          Fail('unsupported table element type in ' + LabelText);
        ReadLimits(Reader, LabelText + ' table');
      end;
    $02:
      ReadLimits(Reader, LabelText + ' memory');
    $03:
      begin
        ValueType := ReadByte(Reader, LabelText + ' global value type');
        if not (ValueType in [$7F, $7E, $7D, $7C, $7B, $70, $6F]) then
          Fail('unsupported global value type in ' + LabelText);
        Mutability := ReadByte(Reader, LabelText + ' global mutability');
        if Mutability > 1 then
          Fail('invalid global mutability in ' + LabelText);
      end;
  else
    Fail(Format('unsupported import kind $%.2x for %s', [Kind, LabelText]));
  end;
end;

procedure ParseImportSection(const Data: TByteArray; StartAt, EndAt: SizeInt;
  Imports: TStringList);
var
  Reader: TByteReader;
  Count, I: Cardinal;
  ModuleName, FieldName: RawByteString;
  Kind: Byte;
  NonFunctionImports: TStringList;
begin
  InitReader(Reader, Data, StartAt, EndAt);
  Count := ReadU32(Reader, 'import vector count');
  if Count > Cardinal(Remaining(Reader) div 3) then
    Fail('import vector count exceeds the remaining section payload');

  NonFunctionImports := TStringList.Create;
  try
    for I := 1 to Count do
    begin
      ModuleName := ReadName(Reader, Format('import %d module name', [I - 1]));
      FieldName := ReadName(Reader, Format('import %d field name', [I - 1]));
      Kind := ReadByte(Reader, Format('import %d kind', [I - 1]));
      ReadImportDescriptor(Reader, Kind, ModuleName, FieldName);
      if Kind <> 0 then
        NonFunctionImports.Add(string(ModuleName) + '.' +
          string(FieldName) + Format(' (kind=%d)', [Kind]))
      else
        Imports.Add(string(ModuleName) + '.' + string(FieldName));
    end;

    if Reader.Pos <> EndAt then
      Fail('Import Section has trailing or unconsumed bytes');
    if NonFunctionImports.Count > 0 then
      Fail('non-function imports are not allowed by this P1 profile: ' +
        NonFunctionImports.CommaText);
  finally
    NonFunctionImports.Free;
  end;
end;

function SectionOrder(SectionId: Byte): LongInt;
begin
  case SectionId of
    1..9: Result := SectionId;
    12: Result := 10; { data-count precedes code and data }
    10: Result := 11;
    11: Result := 12;
  else
    Result := 0;
  end;
end;

procedure ParseWasm(const Data: TByteArray; Imports: TStringList);
var
  Reader: TByteReader;
  SectionId: Byte;
  SectionSize: Cardinal;
  PayloadStart, SectionEnd: SizeInt;
  LastOrder, Order, I: LongInt;
  Seen: array[0..12] of Boolean;
begin
  Imports.Clear;
  Imports.CaseSensitive := True;
  if Length(Data) < 8 then
    Fail('not a WebAssembly module: bad or truncated magic');
  for I := 0 to 3 do
    if Data[I] <> WasmMagic[I] then
      Fail('not a WebAssembly module: bad or truncated magic');
  for I := 0 to 3 do
    if Data[I + 4] <> CoreVersion[I] then
      Fail('not a WebAssembly Core Module version 1 (Component Model is unsupported)');

  FillChar(Seen, SizeOf(Seen), 0);
  LastOrder := 0;
  InitReader(Reader, Data, 8, Length(Data));

  while Reader.Pos < Reader.Limit do
  begin
    SectionId := ReadByte(Reader, 'section id');
    if SectionId > 12 then
      Fail(Format('unknown Core Module section id %d', [SectionId]));

    SectionSize := ReadU32(Reader, 'section size');
    PayloadStart := Reader.Pos;
    if QWord(PayloadStart) + QWord(SectionSize) > QWord(Length(Data)) then
      Fail('section runs past the end of the module');
    SectionEnd := PayloadStart + SizeInt(SectionSize);

    if SectionId <> 0 then
    begin
      if Seen[SectionId] then
        Fail(Format('duplicate Core Module section id %d', [SectionId]));
      Order := SectionOrder(SectionId);
      if Order < LastOrder then
        Fail(Format('Core Module section id %d is out of order', [SectionId]));
      Seen[SectionId] := True;
      LastOrder := Order;
    end;

    if SectionId = 2 then
      ParseImportSection(Data, PayloadStart, SectionEnd, Imports);

    Reader.Pos := SectionEnd;
  end;

  Imports.Sort;
  for I := Imports.Count - 1 downto 1 do
    if Imports[I] = Imports[I - 1] then
      Imports.Delete(I);
end;

procedure AddJsonStringArray(Data: TJSONData; const LabelText: string;
  Values: TStrings);
var
  Arr: TJSONArray;
  I: LongInt;
begin
  if (Data = nil) or (Data.JSONType <> jtArray) then
    Fail(LabelText + ' must be an array of strings');
  Arr := TJSONArray(Data);
  for I := 0 to Arr.Count - 1 do
  begin
    if Arr.Items[I].JSONType <> jtString then
      Fail(LabelText + ' must contain only strings');
    Values.Add(Arr.Items[I].AsString);
  end;
end;

function DeclaredImports(Root: TJSONObject; const ModuleName: string): TStringList;
var
  ModulesData, ModuleData, ImportsData, ReadsFilesData: TJSONData;
  CommonData, FilesData: TJSONData;
  ResultList: TStringList;
  ExplicitList: TStringList;
  ReadsFiles: Boolean;
begin
  ResultList := TStringList.Create;
  ResultList.Sorted := True;
  ResultList.CaseSensitive := True;
  ResultList.Duplicates := dupIgnore;
  ExplicitList := TStringList.Create;
  ExplicitList.CaseSensitive := True;
  ExplicitList.Sorted := True;
  ExplicitList.Duplicates := dupIgnore;
  try
    try
      ModulesData := Root.Find('modules');
    if ((ModulesData = nil) or (ModulesData.JSONType <> jtObject)) then
      Fail('malformed manifest structure: modules must be an object');
    ModuleData := TJSONObject(ModulesData).Find(ModuleName);
    if ((ModuleData = nil) or (ModuleData.JSONType <> jtObject)) then
      Fail(ModuleName + ' is not declared in the manifest');

    ImportsData := TJSONObject(ModuleData).Find('imports');
    if ImportsData <> nil then
    begin
      AddJsonStringArray(ImportsData,
        'manifest modules.' + ModuleName + '.imports', ExplicitList);
      if ExplicitList.Count > 0 then
      begin
        ResultList.Assign(ExplicitList);
        Exit(ResultList);
      end;
    end;

    CommonData := Root.Find('common_imports');
    AddJsonStringArray(CommonData, 'manifest common_imports', ResultList);

    ReadsFiles := False;
    ReadsFilesData := TJSONObject(ModuleData).Find('reads_files');
    if ReadsFilesData <> nil then
    begin
      if ReadsFilesData.JSONType <> jtBoolean then
        Fail('manifest modules.' + ModuleName + '.reads_files must be boolean');
      ReadsFiles := ReadsFilesData.AsBoolean;
    end;

    if ReadsFiles then
    begin
      FilesData := Root.Find('file_imports');
      AddJsonStringArray(FilesData, 'manifest file_imports', ResultList);
    end;

      ResultList.Sort;
      Result := ResultList;
    except
      ResultList.Free;
      raise;
    end;
  finally
    ExplicitList.Free;
  end;
end;

function LoadWasmImports(const FileName: string): TStringList;
var
  Stream: TFileStream;
  Data: TByteArray;
begin
  Result := TStringList.Create;
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    if Stream.Size > High(SizeInt) then
      Fail('WASM module is too large to inspect');
    SetLength(Data, Stream.Size);
    if Length(Data) > 0 then
      Stream.ReadBuffer(Data[0], Length(Data));
  finally
    Stream.Free;
  end;
  try
    ParseWasm(Data, Result);
  except
    Result.Free;
    raise;
  end;
end;

function LoadManifest(const FileName: string): TJSONObject;
var
  Text: TStringList;
  Parser: TJSONParser;
  Data: TJSONData;
begin
  Text := TStringList.Create;
  try
    Text.LoadFromFile(FileName);
    Parser := TJSONParser.Create(Text.Text);
    try
      Data := Parser.Parse;
    finally
      Parser.Free;
    end;
  finally
    Text.Free;
  end;
  if ((Data = nil) or (Data.JSONType <> jtObject)) then
  begin
    Data.Free;
    Fail('manifest root must be a JSON object');
  end;
  Result := TJSONObject(Data);
end;

procedure AppendU32(var Data: TByteArray; Value: Cardinal);
var
  B: Byte;
begin
  repeat
    B := Value and $7F;
    Value := Value shr 7;
    if Value <> 0 then
      B := B or $80;
    SetLength(Data, Length(Data) + 1);
    Data[High(Data)] := B;
  until Value = 0;
end;

procedure AppendByte(var Data: TByteArray; Value: Byte);
begin
  SetLength(Data, Length(Data) + 1);
  Data[High(Data)] := Value;
end;

procedure AppendName(var Data: TByteArray; const Value: RawByteString);
var
  I: SizeInt;
begin
  AppendU32(Data, Length(Value));
  for I := 1 to Length(Value) do
    AppendByte(Data, Ord(Value[I]));
end;

procedure AppendBytes(var Data: TByteArray; const More: TByteArray);
var
  I, StartAt: SizeInt;
begin
  StartAt := Length(Data);
  SetLength(Data, StartAt + Length(More));
  for I := 0 to High(More) do
    Data[StartAt + I] := More[I];
end;

function MakeImportFixture(const ModuleName, FieldName: RawByteString): TByteArray;
var
  Payload, ResultData: TByteArray;
begin
  Payload := nil;
  AppendU32(Payload, 1);
  AppendName(Payload, ModuleName);
  AppendName(Payload, FieldName);
  AppendByte(Payload, 0);
  AppendU32(Payload, 0);

  ResultData := nil;
  AppendByte(ResultData, $00);
  AppendByte(ResultData, $61);
  AppendByte(ResultData, $73);
  AppendByte(ResultData, $6D);
  AppendByte(ResultData, $01);
  AppendByte(ResultData, $00);
  AppendByte(ResultData, $00);
  AppendByte(ResultData, $00);
  AppendByte(ResultData, 2);
  AppendU32(ResultData, Length(Payload));
  AppendBytes(ResultData, Payload);
  Result := ResultData;
end;

procedure AssertSelfTest(Condition: Boolean; const What: string);
begin
  if not Condition then
    Fail('selftest failed: ' + What);
end;

function MakeEmptyModule: TByteArray;
begin
  Result := nil;
  AppendByte(Result, $00);
  AppendByte(Result, $61);
  AppendByte(Result, $73);
  AppendByte(Result, $6D);
  AppendByte(Result, $01);
  AppendByte(Result, $00);
  AppendByte(Result, $00);
  AppendByte(Result, $00);
end;

procedure AppendSection(var ModuleData: TByteArray; SectionId: Byte;
  const Payload: TByteArray);
begin
  AppendByte(ModuleData, SectionId);
  AppendU32(ModuleData, Length(Payload));
  AppendBytes(ModuleData, Payload);
end;

procedure AppendFunctionImport(var Entry: TByteArray;
  const ModuleName, FieldName: RawByteString);
begin
  AppendName(Entry, ModuleName);
  AppendName(Entry, FieldName);
  AppendByte(Entry, $00);
  AppendU32(Entry, 0);
end;

procedure ExpectParseFailure(const Data: TByteArray;
  const ErrorFragment, What: string);
var
  Imports: TStringList;
  FailedAsExpected: Boolean;
begin
  Imports := TStringList.Create;
  try
    FailedAsExpected := False;
    try
      ParseWasm(Data, Imports);
    except
      on E: Exception do
        FailedAsExpected := Pos(ErrorFragment, E.Message) > 0;
    end;
    AssertSelfTest(FailedAsExpected, What + ' (' + ErrorFragment + ')');
  finally
    Imports.Free;
  end;
end;

procedure RunSelfTest;
var
  Imports: TStringList;
  Data, Payload, Entry, FirstEntry, SecondEntry: TByteArray;
  BadNameText: RawByteString;
begin
  Imports := TStringList.Create;
  try
    Data := MakeEmptyModule;
    ParseWasm(Data, Imports);
    AssertSelfTest(Imports.Count = 0, 'module without Import Section is empty');

    Payload := nil;
    AppendU32(Payload, 0);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ParseWasm(Data, Imports);
    AssertSelfTest(Imports.Count = 0, 'valid empty Import Section is empty');

    FirstEntry := nil;
    AppendFunctionImport(FirstEntry, 'wasi_snapshot_preview1', 'fd_write');
    SecondEntry := nil;
    AppendFunctionImport(SecondEntry, 'env', 'fd_write');
    Payload := nil;
    AppendU32(Payload, 2);
    AppendBytes(Payload, FirstEntry);
    AppendBytes(Payload, SecondEntry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ParseWasm(Data, Imports);
    AssertSelfTest((Imports.Count = 2) and
      (Imports.IndexOf('wasi_snapshot_preview1.fd_write') >= 0) and
      (Imports.IndexOf('env.fd_write') >= 0),
      'preserves complete import namespaces');

    Data := MakeImportFixture('wasi_snapshot_preview1', 'fd_read');
    ParseWasm(Data, Imports);
    AssertSelfTest((Imports.Count = 1) and
      (Imports[0] = 'wasi_snapshot_preview1.fd_read'),
      'clears parser state between modules');

    { WebAssembly allows padded u32 encodings within its five-byte bound. }
    Payload := nil;
    AppendByte(Payload, $81);
    AppendByte(Payload, $00);
    AppendBytes(Payload, FirstEntry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ParseWasm(Data, Imports);
    AssertSelfTest((Imports.Count = 1) and
      (Imports[0] = 'wasi_snapshot_preview1.fd_write'),
      'accepts padded u32 vector counts');

    { Hidden entries and arbitrary bytes after the declared vector are invalid. }
    Payload := nil;
    AppendU32(Payload, 0);
    AppendBytes(Payload, FirstEntry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'trailing or unconsumed',
      'rejects an import hidden after a zero count');

    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, FirstEntry);
    AppendByte(Payload, $00);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'trailing or unconsumed',
      'rejects bytes after a valid import');

    { Standard section IDs must be unique and appear in specification order. }
    Payload := nil;
    AppendU32(Payload, 0);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'duplicate Core Module section',
      'rejects a duplicate Import Section');

    Data := MakeEmptyModule;
    AppendSection(Data, 1, nil);
    AppendSection(Data, 1, nil);
    ExpectParseFailure(Data, 'duplicate Core Module section',
      'rejects duplicate standard sections');

    Data := MakeEmptyModule;
    AppendSection(Data, 3, nil);
    AppendSection(Data, 1, nil);
    ExpectParseFailure(Data, 'out of order',
      'rejects out-of-order standard sections');

    { Custom sections are allowed to repeat and may surround standard sections. }
    Data := MakeEmptyModule;
    Payload := nil;
    AppendByte(Payload, Ord('x'));
    AppendSection(Data, 0, Payload);
    Payload := nil;
    AppendU32(Payload, 0);
    AppendSection(Data, 2, Payload);
    Payload := nil;
    AppendByte(Payload, Ord('y'));
    AppendSection(Data, 0, Payload);
    ParseWasm(Data, Imports);
    AssertSelfTest(Imports.Count = 0,
      'allows repeated custom sections between standard sections');

    { Header, section framing and section-size bounds. }
    Data := nil;
    AppendByte(Data, $00);
    AppendByte(Data, $61);
    AppendByte(Data, $73);
    AppendByte(Data, $6D);
    AppendByte(Data, $0D);
    AppendByte(Data, $00);
    AppendByte(Data, $01);
    AppendByte(Data, $00);
    ExpectParseFailure(Data, 'Component Model is unsupported',
      'rejects the Component Model header');

    Data := nil;
    AppendByte(Data, $00);
    AppendByte(Data, $61);
    AppendByte(Data, $73);
    ExpectParseFailure(Data, 'bad or truncated magic',
      'rejects a truncated header');

    Data := MakeEmptyModule;
    AppendByte(Data, 2);
    AppendByte(Data, $40);
    AppendByte(Data, 0);
    ExpectParseFailure(Data, 'past the end',
      'rejects a section extending past the module');

    Data := MakeImportFixture('wasi_snapshot_preview1', 'fd_write');
    AppendByte(Data, 13);
    ExpectParseFailure(Data, 'unknown Core Module section id',
      'rejects unknown section IDs');

    { The fifth u32 byte may not overflow or continue beyond the 32-bit width. }
    Payload := nil;
    AppendByte(Payload, $FF);
    AppendByte(Payload, $FF);
    AppendByte(Payload, $FF);
    AppendByte(Payload, $FF);
    AppendByte(Payload, $10);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'overflows u32',
      'rejects fifth-byte u32 overflow');

    Payload := nil;
    AppendByte(Payload, $80);
    AppendByte(Payload, $80);
    AppendByte(Payload, $80);
    AppendByte(Payload, $80);
    AppendByte(Payload, $80);
    AppendByte(Payload, $00);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'exceeds five bytes',
      'rejects u32 continuation beyond five bytes');

    { Names are UTF-8 byte strings, not arbitrary byte sequences. }
    SetLength(BadNameText, 1);
    BadNameText[1] := AnsiChar($FF);
    Entry := nil;
    AppendName(Entry, 'wasi_snapshot_preview1');
    AppendName(Entry, BadNameText);
    AppendByte(Entry, $00);
    AppendU32(Entry, 0);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'invalid UTF-8',
      'rejects malformed UTF-8 import names');

    { Each import kind is consumed completely before a non-function import fails. }
    Entry := nil;
    AppendName(Entry, 'wasi_snapshot_preview1');
    AppendName(Entry, 'fd_write');
    AppendByte(Entry, $00);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'type index',
      'rejects a truncated function descriptor');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'table');
    AppendByte(Entry, $01);
    AppendByte(Entry, $70);
    AppendByte(Entry, $01);
    AppendByte(Entry, $00);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'maximum',
      'rejects a truncated table descriptor');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'memory');
    AppendByte(Entry, $02);
    AppendByte(Entry, $00);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'minimum',
      'rejects a truncated memory descriptor');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'global');
    AppendByte(Entry, $03);
    AppendByte(Entry, $7F);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'mutability',
      'rejects a truncated global descriptor');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'memory');
    AppendByte(Entry, $02);
    AppendByte(Entry, $00);
    AppendByte(Entry, $01);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'non-function imports are not allowed',
      'rejects a well-formed non-function import');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'memory');
    AppendByte(Entry, $02);
    AppendByte(Entry, $02);
    AppendByte(Entry, $00);
    AppendByte(Entry, $00);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'invalid limits flags',
      'rejects unsupported memory limits flags');

    Entry := nil;
    AppendName(Entry, 'env');
    AppendName(Entry, 'memory');
    AppendByte(Entry, $02);
    AppendByte(Entry, $01);
    AppendByte(Entry, $02);
    AppendByte(Entry, $01);
    Payload := nil;
    AppendU32(Payload, 1);
    AppendBytes(Payload, Entry);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'maximum is smaller',
      'rejects reversed memory limits');

    Payload := nil;
    AppendU32(Payload, 1000);
    Data := MakeEmptyModule;
    AppendSection(Data, 2, Payload);
    ExpectParseFailure(Data, 'count exceeds',
      'rejects an impossible import count before iteration');

    WriteLn('wsm_wasi_imports_check selftest: PASS (parser boundary cases)');
  finally
    Imports.Free;
  end;
end;

procedure PrintUsage;
begin
  WriteLn(StdErr,
    'Usage: wsm-wasi-imports-check --module FILE --name MODULE --manifest FILE [--exact]');
end;

var
  ModulePath, ModuleName, ManifestPath, Arg: string;
  Exact, SelfTest: Boolean;
  I: LongInt;
  Root: TJSONObject;
  Observed, Declared, Unexpected, Missing: TStringList;
  OutputObject: TJSONObject;
  ObservedArray, UnexpectedArray, MissingArray: TJSONArray;
  Ok: Boolean;
  ErrorCode: LongInt;
begin
  ErrorCode := 2;
  try
    ModulePath := '';
    ModuleName := '';
    ManifestPath := 'tools/pascal/wasi-capabilities.json';
    Exact := False;
    SelfTest := False;
    I := 1;
    while I <= ParamCount do
    begin
      Arg := ParamStr(I);
      if Arg = '--module' then
      begin
        Inc(I);
        if I > ParamCount then Fail('missing value for --module');
        ModulePath := ParamStr(I);
      end
      else if Arg = '--name' then
      begin
        Inc(I);
        if I > ParamCount then Fail('missing value for --name');
        ModuleName := ParamStr(I);
      end
      else if Arg = '--manifest' then
      begin
        Inc(I);
        if I > ParamCount then Fail('missing value for --manifest');
        ManifestPath := ParamStr(I);
      end
      else if Arg = '--exact' then
        Exact := True
      else if Arg = '--selftest' then
        SelfTest := True
      else
        Fail('unknown argument: ' + Arg);
      Inc(I);
    end;

    if SelfTest then
    begin
      RunSelfTest;
      Halt(0);
    end;

    if (ModulePath = '') or (ModuleName = '') then
    begin
      PrintUsage;
      Halt(2);
    end;

    ErrorCode := 3;
    Observed := LoadWasmImports(ModulePath);
    try
      ErrorCode := 2;
      Root := LoadManifest(ManifestPath);
      try
        Declared := DeclaredImports(Root, ModuleName);
      finally
        Root.Free;
      end;
    except
      Observed.Free;
      raise;
    end;
    try
      Declared.Sorted := True;
      Declared.CaseSensitive := True;
      Declared.Duplicates := dupIgnore;
      Unexpected := TStringList.Create;
      Missing := TStringList.Create;
      try
        Unexpected.Sorted := True;
        Unexpected.CaseSensitive := True;
        Unexpected.Duplicates := dupIgnore;
        Missing.Sorted := True;
        Missing.CaseSensitive := True;
        Missing.Duplicates := dupIgnore;

        for I := 0 to Observed.Count - 1 do
          if Declared.IndexOf(Observed[I]) < 0 then
            Unexpected.Add(Observed[I]);
        for I := 0 to Declared.Count - 1 do
          if Observed.IndexOf(Declared[I]) < 0 then
            Missing.Add(Declared[I]);

        Ok := (Unexpected.Count = 0) and ((not Exact) or (Missing.Count = 0));

        OutputObject := TJSONObject.Create;
        try
          OutputObject.Add('module', ModuleName);

          ObservedArray := TJSONArray.Create;
          for I := 0 to Observed.Count - 1 do
            ObservedArray.Add(Observed[I]);
          OutputObject.Add('observed', ObservedArray);

          UnexpectedArray := TJSONArray.Create;
          for I := 0 to Unexpected.Count - 1 do
            UnexpectedArray.Add(Unexpected[I]);
          OutputObject.Add('unexpected', UnexpectedArray);

          MissingArray := TJSONArray.Create;
          for I := 0 to Missing.Count - 1 do
            MissingArray.Add(Missing[I]);
          OutputObject.Add('declared_but_absent', MissingArray);

          OutputObject.Add('ok', Ok);
          OutputObject.Add('exact', Exact);
          WriteLn(OutputObject.AsJSON);
        finally
          OutputObject.Free;
        end;

        if Ok then
          ErrorCode := 0
        else
          ErrorCode := 1;
      finally
        Unexpected.Free;
        Missing.Free;
      end;
    finally
      Observed.Free;
      Declared.Free;
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'wsm-wasi-imports-check: ', E.Message);
      if ErrorCode = 0 then ErrorCode := 2;
      Halt(ErrorCode);
    end;
  end;
  if ErrorCode <> 0 then
    Halt(ErrorCode);
end.
