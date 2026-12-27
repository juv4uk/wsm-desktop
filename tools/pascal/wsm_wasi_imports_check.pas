{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Strict WebAssembly Core Module / WASI Preview 1 import checker. }
program wsm_wasi_imports_check;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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

var
  Failed: Boolean;
  FailureText: string;

procedure Fail(const MessageText: string);
begin
  if not Failed then
  begin
    Failed := True;
    FailureText := MessageText;
  end;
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
  Remaining := Reader.Limit - Reader.Pos;
end;

function ReadByte(var Reader: TByteReader; const What: string): Byte;
begin
  if (Reader.Pos < 0) or (Reader.Pos >= Reader.Limit) then
  begin
    Fail('truncated ' + What);
    ReadByte := 0;
    Exit;
  end;
  ReadByte := Reader.Data[Reader.Pos];
  Inc(Reader.Pos);
end;
function ReadU32(var Reader: TByteReader; const What: string): Cardinal;
var
  I, Shift: LongInt;
  B: Byte;
begin
  ReadU32 := 0;
  Shift := 0;
  for I := 0 to 4 do
  begin
    B := ReadByte(Reader, What);
    if Failed then
      Exit;
    if (I = 4) and ((B and $70) <> 0) then
    begin
      Fail(What + ' overflows u32');
      Exit;
    end;
    ReadU32 := ReadU32 or (Cardinal(B and $7F) shl Shift);
    if (B and $80) = 0 then
      Exit;
    if I = 4 then
    begin
      Fail(What + ' exceeds five bytes');
      Exit;
    end;
    Inc(Shift, 7);
  end;
end;
function IsUtf8Continuation(B: Byte): Boolean;
begin
  IsUtf8Continuation := (B and $C0) = $80;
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
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
      B2 := Ord(Value[I + 1]);
      if not IsUtf8Continuation(B2) then
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
    end
    else if (B1 >= $E0) and (B1 <= $EF) then
    begin
      N := 3;
      if I + 2 > Length(Value) then
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
      B2 := Ord(Value[I + 1]);
      B3 := Ord(Value[I + 2]);
      if not IsUtf8Continuation(B2) or not IsUtf8Continuation(B3) then
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
      if (B1 = $E0) and (B2 < $A0) then
      begin
        Fail('overlong UTF-8 in ' + What);
        Exit;
      end;
      if (B1 = $ED) and (B2 >= $A0) then
      begin
        Fail('UTF-8 surrogate in ' + What);
        Exit;
      end;
    end
    else if (B1 >= $F0) and (B1 <= $F4) then
    begin
      N := 4;
      if I + 3 > Length(Value) then
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
      B2 := Ord(Value[I + 1]);
      B3 := Ord(Value[I + 2]);
      B4 := Ord(Value[I + 3]);
      if not IsUtf8Continuation(B2) or
         not IsUtf8Continuation(B3) or
         not IsUtf8Continuation(B4) then
      begin
        Fail('invalid UTF-8 in ' + What);
        Exit;
      end;
      if (B1 = $F0) and (B2 < $90) then
      begin
        Fail('overlong UTF-8 in ' + What);
        Exit;
      end;
      if (B1 = $F4) and (B2 > $8F) then
      begin
        Fail('UTF-8 code point above U+10FFFF in ' + What);
        Exit;
      end;
    end
    else
    begin
      Fail('invalid UTF-8 leading byte in ' + What);
      Exit;
    end;

    Inc(I, N);
  end;
end;
function ReadName(var Reader: TByteReader; const What: string): RawByteString;
var
  ByteLength, I: SizeInt;
begin
  ReadName := '';
  ByteLength := ReadU32(Reader, What + ' length');
  if Failed then
    Exit;
  if ByteLength > Remaining(Reader) then
  begin
    Fail('truncated ' + What);
    Exit;
  end;
  SetLength(ReadName, ByteLength);
  for I := 1 to ByteLength do
  begin
    ReadName[I] := AnsiChar(ReadByte(Reader, What));
    if Failed then
      Exit;
  end;
  ValidateUtf8(ReadName, What);
end;
procedure ReadLimits(var Reader: TByteReader; const What: string);
var
  Flags, Minimum, Maximum: Cardinal;
begin
  Flags := ReadU32(Reader, What + ' limits flags');
  if Failed then
    Exit;
  if (Flags <> 0) and (Flags <> 1) then
  begin
    Fail('invalid limits flags in ' + What);
    Exit;
  end;
  Minimum := ReadU32(Reader, What + ' minimum');
  if Failed then
    Exit;
  if Flags = 1 then
  begin
    Maximum := ReadU32(Reader, What + ' maximum');
    if Failed then
      Exit;
    if Maximum < Minimum then
    begin
      Fail('maximum is smaller than minimum in ' + What);
      Exit;
    end;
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
        if Failed then
          Exit;
        if (ElementType <> $70) and (ElementType <> $6F) then
        begin
          Fail('unsupported table element type in ' + LabelText);
          Exit;
        end;
        ReadLimits(Reader, LabelText + ' table');
      end;
    $02:
      ReadLimits(Reader, LabelText + ' memory');
    $03:
      begin
        ValueType := ReadByte(Reader, LabelText + ' global value type');
        if Failed then
          Exit;
        if not (ValueType in [$7F, $7E, $7D, $7C, $7B, $70, $6F]) then
        begin
          Fail('unsupported global value type in ' + LabelText);
          Exit;
        end;
        Mutability := ReadByte(Reader, LabelText + ' global mutability');
        if Failed then
          Exit;
        if Mutability > 1 then
        begin
          Fail('invalid global mutability in ' + LabelText);
          Exit;
        end;
      end;
  else
    Fail('unsupported import kind $' + LowerCase(IntToHex(Kind, 2)) +
      ' for ' + LabelText);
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
  if Failed then
    Exit;
  if Count > Cardinal(Remaining(Reader) div 3) then
  begin
    Fail('import vector count exceeds the remaining section payload');
    Exit;
  end;

  NonFunctionImports := TStringList.Create;
  for I := 1 to Count do
  begin
    ModuleName := ReadName(Reader, Format('import %d module name', [I - 1]));
    if Failed then
      Break;
    FieldName := ReadName(Reader, Format('import %d field name', [I - 1]));
    if Failed then
      Break;
    Kind := ReadByte(Reader, Format('import %d kind', [I - 1]));
    if Failed then
      Break;
    ReadImportDescriptor(Reader, Kind, ModuleName, FieldName);
    if Failed then
      Break;
    if Kind <> 0 then
      NonFunctionImports.Add(string(ModuleName) + '.' +
        string(FieldName) + Format(' (kind=%d)', [Kind]))
    else
      Imports.Add(string(ModuleName) + '.' + string(FieldName));
  end;

  if not Failed then
    if Reader.Pos <> EndAt then
      Fail('Import Section has trailing or unconsumed bytes');
  if not Failed then
    if NonFunctionImports.Count > 0 then
      Fail('non-function imports are not allowed by this P1 profile: ' +
        NonFunctionImports.CommaText);
  NonFunctionImports.Free;
end;
function SectionOrder(SectionId: Byte): LongInt;
begin
  case SectionId of
    1..9: SectionOrder := SectionId;
    12: SectionOrder := 10; { data-count precedes code and data }
    10: SectionOrder := 11;
    11: SectionOrder := 12;
  else
    SectionOrder := 0;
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
  begin
    Fail('not a WebAssembly module: bad or truncated magic');
    Exit;
  end;
  for I := 0 to 3 do
    if Data[I] <> WasmMagic[I] then
    begin
      Fail('not a WebAssembly module: bad or truncated magic');
      Exit;
    end;
  for I := 0 to 3 do
    if Data[I + 4] <> CoreVersion[I] then
    begin
      Fail('not a WebAssembly Core Module version 1 (Component Model is unsupported)');
      Exit;
    end;

  FillChar(Seen, SizeOf(Seen), 0);
  LastOrder := 0;
  InitReader(Reader, Data, 8, Length(Data));

  while Reader.Pos < Reader.Limit do
  begin
    SectionId := ReadByte(Reader, 'section id');
    if Failed then
      Exit;
    if SectionId > 12 then
    begin
      Fail(Format('unknown Core Module section id %d', [SectionId]));
      Exit;
    end;

    SectionSize := ReadU32(Reader, 'section size');
    if Failed then
      Exit;
    PayloadStart := Reader.Pos;
    if QWord(PayloadStart) + QWord(SectionSize) > QWord(Length(Data)) then
    begin
      Fail('section runs past the end of the module');
      Exit;
    end;
    SectionEnd := PayloadStart + SizeInt(SectionSize);

    if SectionId <> 0 then
    begin
      if Seen[SectionId] then
      begin
        Fail(Format('duplicate Core Module section id %d', [SectionId]));
        Exit;
      end;
      Order := SectionOrder(SectionId);
      if Order < LastOrder then
      begin
        Fail(Format('Core Module section id %d is out of order', [SectionId]));
        Exit;
      end;
      Seen[SectionId] := True;
      LastOrder := Order;
    end;

    if SectionId = 2 then
    begin
      ParseImportSection(Data, PayloadStart, SectionEnd, Imports);
      if Failed then
        Exit;
    end;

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
  begin
    Fail(LabelText + ' must be an array of strings');
    Exit;
  end;
  Arr := TJSONArray(Data);
  for I := 0 to Arr.Count - 1 do
  begin
    if Arr.Items[I].JSONType <> jtString then
    begin
      Fail(LabelText + ' must contain only strings');
      Exit;
    end;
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

  ModulesData := Root.Find('modules');
  if ((ModulesData = nil) or (ModulesData.JSONType <> jtObject)) then
    Fail('malformed manifest structure: modules must be an object');
  if not Failed then
  begin
    ModuleData := TJSONObject(ModulesData).Find(ModuleName);
    if ((ModuleData = nil) or (ModuleData.JSONType <> jtObject)) then
      Fail(ModuleName + ' is not declared in the manifest');
  end;

  if not Failed then
  begin
    ImportsData := TJSONObject(ModuleData).Find('imports');
    if ImportsData <> nil then
    begin
      AddJsonStringArray(ImportsData,
        'manifest modules.' + ModuleName + '.imports', ExplicitList);
      if (not Failed) and (ExplicitList.Count > 0) then
      begin
        ResultList.Assign(ExplicitList);
        ExplicitList.Free;
        DeclaredImports := ResultList;
        Exit;
      end;
    end;
  end;

  if not Failed then
  begin
    CommonData := Root.Find('common_imports');
    AddJsonStringArray(CommonData, 'manifest common_imports', ResultList);
  end;

  if not Failed then
  begin
    ReadsFiles := False;
    ReadsFilesData := TJSONObject(ModuleData).Find('reads_files');
    if ReadsFilesData <> nil then
    begin
      if ReadsFilesData.JSONType <> jtBoolean then
        Fail('manifest modules.' + ModuleName + '.reads_files must be boolean')
      else
        ReadsFiles := ReadsFilesData.AsBoolean;
    end;
    if (not Failed) and ReadsFiles then
    begin
      FilesData := Root.Find('file_imports');
      AddJsonStringArray(FilesData, 'manifest file_imports', ResultList);
    end;
  end;

  ExplicitList.Free;
  if Failed then
  begin
    ResultList.Free;
    DeclaredImports := nil;
    Exit;
  end;
  ResultList.Sort;
  DeclaredImports := ResultList;
end;
function LoadWasmImports(const FileName: string): TStringList;
var
  Stream: THandleStream;
  Handle: THandle;
  Data: TByteArray;
begin
  LoadWasmImports := TStringList.Create;
  Handle := FileOpen(FileName, fmOpenRead or fmShareDenyNone);
  if Handle < 0 then
  begin
    Fail('Unable to open file "' + FileName + '": ' +
      SysErrorMessage(GetLastOSError));
    LoadWasmImports.Free;
    LoadWasmImports := nil;
    Exit;
  end;
  Stream := THandleStream.Create(Handle);
  if Stream.Size > High(SizeInt) then
    Fail('WASM module is too large to inspect');
  SetLength(Data, Stream.Size);
  if Length(Data) > 0 then
    Stream.ReadBuffer(Data[0], Length(Data));
  Stream.Free;
  if Failed then
  begin
    LoadWasmImports.Free;
    LoadWasmImports := nil;
    Exit;
  end;
  ParseWasm(Data, LoadWasmImports);
  if Failed then
  begin
    LoadWasmImports.Free;
    LoadWasmImports := nil;
  end;
end;
function LoadManifest(const FileName: string): TJSONObject;
var
  Text: TStringList;
  Parser: TJSONParser;
  Data: TJSONData;
begin
  Text := TStringList.Create;
  if not FileExists(FileName) then
  begin
    Fail('Unable to open file "' + FileName + '": ' +
      SysErrorMessage(GetLastOSError));
    Text.Free;
    LoadManifest := nil;
    Exit;
  end;
  Text.LoadFromFile(FileName);
  Parser := TJSONParser.Create(Text.Text);
  Data := Parser.Parse;
  Parser.Free;
  Text.Free;
  if ((Data = nil) or (Data.JSONType <> jtObject)) then
  begin
    Data.Free;
    Fail('manifest root must be a JSON object');
    LoadManifest := nil;
    Exit;
  end;
  LoadManifest := TJSONObject(Data);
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
  MakeImportFixture := ResultData;
end;

procedure AssertSelfTest(Condition: Boolean; const What: string);
begin
  if not Condition then
    Fail('selftest failed: ' + What);
end;
function MakeEmptyModule: TByteArray;
begin
  MakeEmptyModule := nil;
  AppendByte(MakeEmptyModule, $00);
  AppendByte(MakeEmptyModule, $61);
  AppendByte(MakeEmptyModule, $73);
  AppendByte(MakeEmptyModule, $6D);
  AppendByte(MakeEmptyModule, $01);
  AppendByte(MakeEmptyModule, $00);
  AppendByte(MakeEmptyModule, $00);
  AppendByte(MakeEmptyModule, $00);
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
  Failed := False;
  FailureText := '';
  ParseWasm(Data, Imports);
  FailedAsExpected := Failed and (Pos(ErrorFragment, FailureText) > 0);
  Failed := False;
  FailureText := '';
  AssertSelfTest(FailedAsExpected, What + ' (' + ErrorFragment + ')');
  Imports.Free;
end;
procedure RunSelfTest;
var
  Imports: TStringList;
  Data, Payload, Entry, FirstEntry, SecondEntry: TByteArray;
  BadNameText: RawByteString;
begin
  Imports := TStringList.Create;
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
  Imports.Free;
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
  Failed := False;
  FailureText := '';
  ErrorCode := 2;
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
      if I > ParamCount then
      begin
        Fail('missing value for --module');
        Break;
      end;
      ModulePath := ParamStr(I);
    end
    else if Arg = '--name' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        Fail('missing value for --name');
        Break;
      end;
      ModuleName := ParamStr(I);
    end
    else if Arg = '--manifest' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        Fail('missing value for --manifest');
        Break;
      end;
      ManifestPath := ParamStr(I);
    end
    else if Arg = '--exact' then
      Exact := True
    else if Arg = '--selftest' then
      SelfTest := True
    else
    begin
      Fail('unknown argument: ' + Arg);
      Break;
    end;
    Inc(I);
  end;

  if Failed then
  begin
    WriteLn(StdErr, 'wsm-wasi-imports-check: ', FailureText);
    Halt(ErrorCode);
  end;

  if SelfTest then
  begin
    RunSelfTest;
    if Failed then
    begin
      WriteLn(StdErr, 'wsm-wasi-imports-check: ', FailureText);
      Halt(ErrorCode);
    end;
    Halt(0);
  end;

  if (ModulePath = '') or (ModuleName = '') then
  begin
    PrintUsage;
    Halt(2);
  end;

  ErrorCode := 3;
  Observed := LoadWasmImports(ModulePath);
  if Failed then
  begin
    WriteLn(StdErr, 'wsm-wasi-imports-check: ', FailureText);
    Halt(ErrorCode);
  end;

  ErrorCode := 2;
  Root := LoadManifest(ManifestPath);
  Declared := nil;
  if not Failed then
    Declared := DeclaredImports(Root, ModuleName);
  Root.Free;
  if Failed then
  begin
    Observed.Free;
    WriteLn(StdErr, 'wsm-wasi-imports-check: ', FailureText);
    Halt(ErrorCode);
  end;

  Declared.Sorted := True;
  Declared.CaseSensitive := True;
  Declared.Duplicates := dupIgnore;
  Unexpected := TStringList.Create;
  Missing := TStringList.Create;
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
  OutputObject.Free;

  if Ok then
    ErrorCode := 0
  else
    ErrorCode := 1;
  Unexpected.Free;
  Missing.Free;
  Observed.Free;
  Declared.Free;
  if ErrorCode <> 0 then
    Halt(ErrorCode);
end.
