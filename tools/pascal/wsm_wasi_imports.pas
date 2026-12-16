{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Native Free Pascal Preview 1 import auditor.
  Parses the WebAssembly Core Module framing and Import Section fail-closed.
  It is a build/audit utility, not a WASI host or a complete wasm validator. }
program wsm_wasi_imports;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser;

type
  TByteArray = array of Byte;

  EWasmAudit = class(Exception);

  TByteReader = class
  private
    FData: TByteArray;
    FPosition: SizeInt;
    FEnd: SizeInt;
  public
    constructor Create(const AData: TByteArray; AStart, AEnd: SizeInt);
    function Remaining: SizeInt;
    function ReadByte(const What: string): Byte;
    function ReadU32(const What: string): Cardinal;
    function ReadName(const What: string): UTF8String;
    property Position: SizeInt read FPosition;
  end;

procedure AppendByte(var Data: TByteArray; Value: Byte);
var
  N: SizeInt;
begin
  N := Length(Data);
  SetLength(Data, N + 1);
  Data[N] := Value;
end;

procedure AppendBytes(var Data: TByteArray; const More: TByteArray);
var
  N, M: SizeInt;
begin
  N := Length(Data);
  M := Length(More);
  if M = 0 then Exit;
  SetLength(Data, N + M);
  Move(More[0], Data[N], M);
end;

procedure AppendULEB(var Data: TByteArray; Value: Cardinal);
var
  B: Byte;
begin
  repeat
    B := Value and $7F;
    Value := Value shr 7;
    if Value <> 0 then
      B := B or $80;
    AppendByte(Data, B);
  until Value = 0;
end;

procedure AppendName(var Data: TByteArray; const Value: RawByteString);
var
  I: SizeInt;
begin
  AppendULEB(Data, Length(Value));
  for I := 1 to Length(Value) do
    AppendByte(Data, Ord(Value[I]));
end;

function ValidUTF8(const Value: RawByteString): Boolean;
var
  I, N: SizeInt;
  C, C2, C3, C4: Byte;
begin
  Result := False;
  I := 1;
  N := Length(Value);
  while I <= N do
  begin
    C := Ord(Value[I]);
    if C <= $7F then
      Inc(I)
    else if (C >= $C2) and (C <= $DF) then
    begin
      if I + 1 > N then Exit;
      C2 := Ord(Value[I + 1]);
      if (C2 < $80) or (C2 > $BF) then Exit;
      Inc(I, 2);
    end
    else if (C >= $E0) and (C <= $EF) then
    begin
      if I + 2 > N then Exit;
      C2 := Ord(Value[I + 1]);
      C3 := Ord(Value[I + 2]);
      if (C3 < $80) or (C3 > $BF) then Exit;
      if (C = $E0) and ((C2 < $A0) or (C2 > $BF)) then Exit;
      if (C = $ED) and ((C2 < $80) or (C2 > $9F)) then Exit;
      if (C <> $E0) and (C <> $ED) and ((C2 < $80) or (C2 > $BF)) then Exit;
      Inc(I, 3);
    end
    else if (C >= $F0) and (C <= $F4) then
    begin
      if I + 3 > N then Exit;
      C2 := Ord(Value[I + 1]);
      C3 := Ord(Value[I + 2]);
      C4 := Ord(Value[I + 3]);
      if (C3 < $80) or (C3 > $BF) or (C4 < $80) or (C4 > $BF) then Exit;
      if (C = $F0) and ((C2 < $90) or (C2 > $BF)) then Exit;
      if (C = $F4) and ((C2 < $80) or (C2 > $8F)) then Exit;
      if (C <> $F0) and (C <> $F4) and ((C2 < $80) or (C2 > $BF)) then Exit;
      Inc(I, 4);
    end
    else
      Exit;
  end;
  Result := True;
end;

constructor TByteReader.Create(const AData: TByteArray; AStart, AEnd: SizeInt);
begin
  inherited Create;
  if (AStart < 0) or (AEnd < AStart) or (AEnd > Length(AData)) then
    raise EWasmAudit.Create('invalid section bounds');
  FData := AData;
  FPosition := AStart;
  FEnd := AEnd;
end;

function TByteReader.Remaining: SizeInt;
begin
  Result := FEnd - FPosition;
end;

function TByteReader.ReadByte(const What: string): Byte;
begin
  if FPosition >= FEnd then
    raise EWasmAudit.Create('unexpected end of section while reading ' + What);
  Result := FData[FPosition];
  Inc(FPosition);
end;

function TByteReader.ReadU32(const What: string): Cardinal;
var
  I: Integer;
  B, Payload: Byte;
  Acc: QWord;
begin
  Acc := 0;
  for I := 0 to 4 do
  begin
    B := ReadByte(What);
    Payload := B and $7F;
    if (I = 4) and (Payload > $0F) then
      raise EWasmAudit.Create('u32 LEB128 overflow while reading ' + What);
    Acc := Acc or (QWord(Payload) shl (7 * I));
    if (B and $80) = 0 then
    begin
      Result := Cardinal(Acc);
      Exit;
    end;
    if I = 4 then
      raise EWasmAudit.Create('u32 LEB128 exceeds five bytes while reading ' + What);
  end;
  raise EWasmAudit.Create('invalid u32 LEB128 while reading ' + What);
end;

function TByteReader.ReadName(const What: string): UTF8String;
var
  Count: Cardinal;
  Raw: RawByteString;
begin
  Count := ReadU32(What + ' length');
  if QWord(Count) > QWord(Remaining) then
    raise EWasmAudit.Create(What + ' runs past the end of the section');
  SetLength(Raw, Count);
  if Count > 0 then
  begin
    Move(FData[FPosition], Raw[1], Count);
    Inc(FPosition, Count);
  end;
  if not ValidUTF8(Raw) then
    raise EWasmAudit.Create('invalid UTF-8 in ' + What);
  Result := UTF8String(Raw);
end;

procedure ReadLimits(Reader: TByteReader; const What: string);
var
  Flags, Minimum, Maximum: Cardinal;
begin
  Flags := Reader.ReadU32(What + ' flags');
  if (Flags <> 0) and (Flags <> 1) then
    raise EWasmAudit.Create('unsupported ' + What + ' limits flags');
  Minimum := Reader.ReadU32(What + ' minimum');
  if (Flags and 1) <> 0 then
  begin
    Maximum := Reader.ReadU32(What + ' maximum');
    if Maximum < Minimum then
      raise EWasmAudit.Create(What + ' maximum is smaller than minimum');
  end;
end;

procedure ReadImportDescriptor(Reader: TByteReader; Kind: Byte;
  const ModuleName, FieldName: UTF8String; NonFunctions: TStrings);
var
  LabelText: string;
  ElementType, ValueType, Mutability: Byte;
begin
  LabelText := string(ModuleName) + '.' + string(FieldName) + ' descriptor';
  case Kind of
    $00:
      Reader.ReadU32(LabelText + ' type index');
    $01:
      begin
        ElementType := Reader.ReadByte(LabelText + ' element type');
        if (ElementType <> $70) and (ElementType <> $6F) then
          raise EWasmAudit.Create('unsupported table element type');
        ReadLimits(Reader, LabelText + ' table');
        NonFunctions.Add(string(ModuleName) + '.' + string(FieldName) + ' (kind=1)');
      end;
    $02:
      begin
        ReadLimits(Reader, LabelText + ' memory');
        NonFunctions.Add(string(ModuleName) + '.' + string(FieldName) + ' (kind=2)');
      end;
    $03:
      begin
        ValueType := Reader.ReadByte(LabelText + ' value type');
        if (ValueType <> $7F) and (ValueType <> $7E) and
           (ValueType <> $7D) and (ValueType <> $7C) and
           (ValueType <> $7B) and (ValueType <> $70) and
           (ValueType <> $6F) then
          raise EWasmAudit.Create('unsupported global value type');
        Mutability := Reader.ReadByte(LabelText + ' mutability');
        if (Mutability <> 0) and (Mutability <> 1) then
          raise EWasmAudit.Create('invalid global mutability');
        NonFunctions.Add(string(ModuleName) + '.' + string(FieldName) + ' (kind=3)');
      end;
  else
    raise EWasmAudit.Create(Format('unsupported import kind $%.2x', [Kind]));
  end;
end;

procedure ParseImportSection(const Data: TByteArray; StartAt, EndAt: SizeInt;
  Imports: TStrings);
var
  Reader: TByteReader;
  Count, I: Cardinal;
  ModuleName, FieldName: UTF8String;
  Kind: Byte;
  NonFunctions: TStringList;
begin
  Reader := TByteReader.Create(Data, StartAt, EndAt);
  NonFunctions := TStringList.Create;
  try
    Count := Reader.ReadU32('import vector count');
    if QWord(Count) > QWord(Reader.Remaining) div 3 then
      raise EWasmAudit.Create('import vector count exceeds the remaining section payload');
    if Count > 0 then
    for I := 0 to Count - 1 do
    begin
      ModuleName := Reader.ReadName(Format('import %d module name', [I]));
      FieldName := Reader.ReadName(Format('import %d field name', [I]));
      Kind := Reader.ReadByte(Format('import %d kind', [I]));
      ReadImportDescriptor(Reader, Kind, ModuleName, FieldName, NonFunctions);
      if Kind = 0 then
        Imports.Add(string(ModuleName) + '.' + string(FieldName));
    end;
    if Reader.Position <> EndAt then
      raise EWasmAudit.Create('Import Section has trailing or unconsumed bytes');
    if NonFunctions.Count > 0 then
      raise EWasmAudit.Create('non-function imports are not allowed by this P1 profile: ' +
        NonFunctions.CommaText);
  finally
    NonFunctions.Free;
    Reader.Free;
  end;
end;

function SectionOrder(SectionID: Byte): Integer;
begin
  case SectionID of
    1..9: Result := SectionID;
    12: Result := 10;
    10: Result := 11;
    11: Result := 12;
  else
    Result := 0;
  end;
end;

function ParseWasmImports(const Data: TByteArray): TStringList;
var
  I, Offset, SectionStart, SectionEnd: SizeInt;
  SectionID: Byte;
  SizeReader: TByteReader;
  SectionSize: Cardinal;
  LastOrder: Integer;
  Seen: array[1..12] of Boolean;
  Order: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  try
    if Length(Data) < 8 then
      raise EWasmAudit.Create('not a WebAssembly module: bad or truncated magic');
    if (Data[0] <> 0) or (Data[1] <> Ord('a')) or
       (Data[2] <> Ord('s')) or (Data[3] <> Ord('m')) then
      raise EWasmAudit.Create('not a WebAssembly module: bad or truncated magic');
    if (Data[4] <> 1) or (Data[5] <> 0) or
       (Data[6] <> 0) or (Data[7] <> 0) then
      raise EWasmAudit.Create('not a WebAssembly Core Module version 1 (Component Model is unsupported)');

    FillChar(Seen, SizeOf(Seen), 0);
    LastOrder := 0;
    Offset := 8;
    while Offset < Length(Data) do
    begin
      SectionID := Data[Offset];
      Inc(Offset);
      if SectionID > 12 then
        raise EWasmAudit.Create(Format('unknown Core Module section id %d', [SectionID]));
      SizeReader := TByteReader.Create(Data, Offset, Length(Data));
      try
        SectionSize := SizeReader.ReadU32('section size');
        Offset := SizeReader.Position;
      finally
        SizeReader.Free;
      end;
      if QWord(SectionSize) > QWord(Length(Data) - Offset) then
        raise EWasmAudit.Create('section runs past the end of the module');
      SectionStart := Offset;
      SectionEnd := Offset + SectionSize;

      if SectionID <> 0 then
      begin
        if Seen[SectionID] then
          raise EWasmAudit.Create(Format('duplicate Core Module section id %d', [SectionID]));
        Seen[SectionID] := True;
        Order := SectionOrder(SectionID);
        if Order < LastOrder then
          raise EWasmAudit.Create(Format('Core Module section id %d is out of order', [SectionID]));
        LastOrder := Order;
      end;
      if SectionID = 2 then
        ParseImportSection(Data, SectionStart, SectionEnd, Result);
      Offset := SectionEnd;
    end;
  except
    Result.Free;
    Result := nil;
    raise;
  end;
end;

function ReadBytesFromFile(const FileName: string): TByteArray;
var
  Stream: TFileStream;
begin
  Result := nil;
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    if Stream.Size > 536870912 then
      raise EWasmAudit.Create('input file exceeds 512 MiB audit limit');
    SetLength(Result, Stream.Size);
    if Stream.Size > 0 then
    begin
      Stream.Position := 0;
      Stream.ReadBuffer(Result[0], Stream.Size);
    end;
  finally
    Stream.Free;
  end;
end;

function ReadTextFromFile(const FileName: string): string;
var
  Stream: TFileStream;
  N: SizeInt;
begin
  Result := '';
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    if Stream.Size > 16777216 then
      raise EWasmAudit.Create('manifest exceeds 16 MiB audit limit');
    N := Stream.Size;
    SetLength(Result, N);
    if N > 0 then
    begin
      Stream.Position := 0;
      Stream.ReadBuffer(Result[1], N);
    end;
  finally
    Stream.Free;
  end;
end;

procedure AddStringArray(Target: TStrings; Data: TJSONData; const LabelText: string);
var
  A: TJSONArray;
  I: Integer;
begin
  if not (Data is TJSONArray) then
    raise EWasmAudit.Create(LabelText + ' must be an array of strings');
  A := TJSONArray(Data);
  for I := 0 to A.Count - 1 do
  begin
    if A.Items[I].JSONType <> jtString then
      raise EWasmAudit.Create(LabelText + ' must contain only strings');
    Target.Add(A.Items[I].AsString);
  end;
end;

function ReadDeclaredImports(const ManifestPath, ModuleName: string): TStringList;
var
  Parser: TJSONParser;
  RootData, ModulesData, SpecData, ImportsData, CommonData, FilesData, ReadsData: TJSONData;
  Root, Modules, Spec: TJSONObject;
  ExplicitImports, CommonImports, FileImports: TStringList;
  ManifestText: string;
  I: Integer;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  ExplicitImports := TStringList.Create;
  ExplicitImports.Sorted := True;
  ExplicitImports.Duplicates := dupIgnore;
  CommonImports := TStringList.Create;
  CommonImports.Sorted := True;
  CommonImports.Duplicates := dupIgnore;
  FileImports := TStringList.Create;
  FileImports.Sorted := True;
  FileImports.Duplicates := dupIgnore;
  Parser := nil;
  RootData := nil;
  try
    try
      ManifestText := ReadTextFromFile(ManifestPath);
    Parser := TJSONParser.Create(ManifestText);
    RootData := Parser.Parse;
    if not (RootData is TJSONObject) then
      raise EWasmAudit.Create('malformed manifest structure: root must be an object');
    Root := TJSONObject(RootData);
    ModulesData := Root.Find('modules');
    if not (ModulesData is TJSONObject) then
      raise EWasmAudit.Create('malformed manifest structure: modules must be an object');
    Modules := TJSONObject(ModulesData);
    SpecData := Modules.Find(ModuleName);
    if not (SpecData is TJSONObject) then
      raise EWasmAudit.Create('module ' + ModuleName + ' is not declared in the manifest');
    Spec := TJSONObject(SpecData);

    ImportsData := Spec.Find('imports');
    if ImportsData <> nil then
    begin
      AddStringArray(ExplicitImports, ImportsData, 'modules.' + ModuleName + '.imports');
      if ExplicitImports.Count > 0 then
      begin
        for I := 0 to ExplicitImports.Count - 1 do
          Result.Add(ExplicitImports[I]);
        Exit;
      end;
    end;

    CommonData := Root.Find('common_imports');
    AddStringArray(CommonImports, CommonData, 'common_imports');
    FilesData := Root.Find('file_imports');
    if FilesData <> nil then
      AddStringArray(FileImports, FilesData, 'file_imports');
    ReadsData := Spec.Find('reads_files');
    if ReadsData <> nil then
    begin
      if ReadsData.JSONType <> jtBoolean then
        raise EWasmAudit.Create('modules.' + ModuleName + '.reads_files must be boolean');
      if ReadsData.AsBoolean then
        for I := 0 to FileImports.Count - 1 do
          Result.Add(FileImports[I]);
    end;
    for I := 0 to CommonImports.Count - 1 do
      Result.Add(CommonImports[I]);
    except
      Result.Free;
      Result := nil;
      raise;
    end;
  finally
    RootData.Free;
    Parser.Free;
    ExplicitImports.Free;
    CommonImports.Free;
    FileImports.Free;
  end;
end;

function CompareImports(Declared, Observed: TStrings; Exact: Boolean;
  Unexpected, Missing: TStrings): Boolean;
var
  I: Integer;
begin
  Unexpected.Clear;
  Missing.Clear;
  for I := 0 to Observed.Count - 1 do
    if Declared.IndexOf(Observed[I]) < 0 then
      Unexpected.Add(Observed[I]);
  if Exact then
    for I := 0 to Declared.Count - 1 do
      if Observed.IndexOf(Declared[I]) < 0 then
        Missing.Add(Declared[I]);
  Result := (Unexpected.Count = 0) and (Missing.Count = 0);
end;

function BuildReport(const ModuleName: string; Observed, Unexpected, Missing: TStrings;
  Exact, Ok: Boolean): string;
var
  Root: TJSONObject;
  A: TJSONArray;
  I: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('module', ModuleName);
    A := TJSONArray.Create;
    for I := 0 to Observed.Count - 1 do A.Add(Observed[I]);
    Root.Add('observed', A);
    Root.Add('ok', Ok);
    A := TJSONArray.Create;
    for I := 0 to Unexpected.Count - 1 do A.Add(Unexpected[I]);
    Root.Add('unexpected', A);
    A := TJSONArray.Create;
    for I := 0 to Missing.Count - 1 do A.Add(Missing[I]);
    Root.Add('declared_but_absent', A);
    Root.Add('exact', Exact);
    Root.Add('note', 'exact=True: a declared import that is absent fails the check. exact=False: it is reported only.');
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

function AuditModule(const ModulePath, ManifestPath, ModuleName: string;
  Exact: Boolean; out Report, ErrorText: string): Integer;
var
  Data: TByteArray;
  Observed, Declared, Unexpected, Missing: TStringList;
  Ok: Boolean;
begin
  Result := 3;
  Report := '';
  ErrorText := '';
  Observed := nil;
  Declared := nil;
  Unexpected := TStringList.Create;
  Missing := TStringList.Create;
  try
    try
      Data := ReadBytesFromFile(ModulePath);
      Observed := ParseWasmImports(Data);
    except
      on E: Exception do
      begin
        ErrorText := 'cannot parse module ' + ModulePath + ': ' + E.Message;
        Exit(3);
      end;
    end;
    try
      Declared := ReadDeclaredImports(ManifestPath, ModuleName);
    except
      on E: Exception do
      begin
        ErrorText := 'cannot read manifest: ' + E.Message;
        Exit(2);
      end;
    end;
    Ok := CompareImports(Declared, Observed, Exact, Unexpected, Missing);
    Report := BuildReport(ModuleName, Observed, Unexpected, Missing, Exact, Ok);
    if Ok then Result := 0 else Result := 1;
  finally
    Missing.Free;
    Unexpected.Free;
    Declared.Free;
    Observed.Free;
  end;
end;


function BuildObservationReport(const ModulePath: string; Observed: TStrings): string;
var
  Root: TJSONObject;
  A: TJSONArray;
  I: Integer;
begin
  Root := TJSONObject.Create;
  try
    Root.Add('schema', 'wsm-wasi-import-observation/1');
    Root.Add('module', ModulePath);
    Root.Add('observed_count', Observed.Count);
    A := TJSONArray.Create;
    for I := 0 to Observed.Count - 1 do
      A.Add(Observed[I]);
    Root.Add('observed', A);
    Root.Add('verdict', 'NOT_VERIFIED');
    Root.Add('capability_authorized', False);
    Root.Add('note',
      'Observation only. No ratified capability profile was supplied; import enumeration is not authorization.');
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

function ObserveModule(const ModulePath: string;
  out Report, ErrorText: string): Integer;
var
  Data: TByteArray;
  Observed: TStringList;
begin
  Result := 3;
  Report := '';
  ErrorText := '';
  Observed := nil;
  try
    try
      Data := ReadBytesFromFile(ModulePath);
      Observed := ParseWasmImports(Data);
      Report := BuildObservationReport(ModulePath, Observed);
      Result := 0;
    except
      on E: Exception do
      begin
        ErrorText := 'cannot observe module ' + ModulePath + ': ' + E.Message;
        Result := 3;
      end;
    end;
  finally
    Observed.Free;
  end;
end;

procedure Check(Condition: Boolean; const LabelText: string; var Failures: Integer);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL ', LabelText);
  end;
end;

function MakeWasm(const ImportEntry: TByteArray; IncludeImport: Boolean): TByteArray;
var
  Payload: TByteArray;
  I: Integer;
begin
  Result := nil;
  AppendByte(Result, 0);
  AppendByte(Result, Ord('a'));
  AppendByte(Result, Ord('s'));
  AppendByte(Result, Ord('m'));
  AppendByte(Result, 1);
  AppendByte(Result, 0);
  AppendByte(Result, 0);
  AppendByte(Result, 0);
  if IncludeImport then
  begin
    AppendByte(Payload, 1);
    AppendBytes(Payload, ImportEntry);
    AppendByte(Result, 2);
    AppendULEB(Result, Length(Payload));
    for I := 0 to Length(Payload) - 1 do
      AppendByte(Result, Payload[I]);
  end;
end;

function MakeFunctionImport(const ModuleName, FieldName: RawByteString): TByteArray;
begin
  Result := nil;
  AppendName(Result, ModuleName);
  AppendName(Result, FieldName);
  AppendByte(Result, 0);
  AppendByte(Result, 0);
end;

function RunSelfTest: Integer;
var
  Failures: Integer;
  Data, Entry, Bad, Payload: TByteArray;
  Imports: TStringList;
  Unexpected, Missing, Declared, Observed: TStringList;
  Raised: Boolean;
  ObservationText: string;
begin
  Failures := 0;
  Entry := MakeFunctionImport('wasi_snapshot_preview1', 'fd_write');
  Data := MakeWasm(nil, False);
  Imports := ParseWasmImports(Data);
  try
    Check(Imports.Count = 0, 'no import section gives an empty set', Failures);
  finally
    Imports.Free;
  end;
  Data := MakeWasm(Entry, True);
  Imports := ParseWasmImports(Data);
  try
    Check((Imports.Count = 1) and
      (Imports[0] = 'wasi_snapshot_preview1.fd_write'),
      'function import preserves full namespace', Failures);
  finally
    Imports.Free;
  end;
  Bad := Copy(Data, 0, Length(Data));
  AppendByte(Bad, 0);
  { Trailing bytes belong inside the import section, so extend its declared size. }
  Bad[9] := Bad[9] + 1;
  Raised := False;
  try
    Imports := ParseWasmImports(Bad);
    Imports.Free;
  except
    on EWasmAudit do Raised := True;
  end;
  Check(Raised, 'trailing import section byte is rejected', Failures);

  Bad := MakeWasm(nil, False);
  AppendByte(Bad, 2);
  AppendByte(Bad, 1);
  AppendByte(Bad, 0);
  AppendByte(Bad, 2);
  AppendByte(Bad, 1);
  AppendByte(Bad, 0);
  Raised := False;
  try
    Imports := ParseWasmImports(Bad);
    Imports.Free;
  except
    on EWasmAudit do Raised := True;
  end;
  Check(Raised, 'duplicate import section is rejected', Failures);

  { Invalid UTF-8 in a name must not be accepted as a distinct capability. }
  Payload := nil;
  AppendByte(Payload, 1);
  AppendByte(Payload, 1);
  AppendByte(Payload, Ord('x'));
  AppendByte(Payload, 1);
  AppendByte(Payload, $FF);
  AppendByte(Payload, 0);
  AppendByte(Payload, 0);
  Bad := MakeWasm(nil, False);
  AppendByte(Bad, 2);
  AppendULEB(Bad, Length(Payload));
  AppendBytes(Bad, Payload);
  Raised := False;
  try
    Imports := ParseWasmImports(Bad);
    Imports.Free;
  except
    on EWasmAudit do Raised := True;
  end;
  Check(Raised, 'invalid UTF-8 import name is rejected', Failures);

  { A valid empty Import Section is a one-byte vector count of zero. }
  Bad := MakeWasm(nil, False);
  AppendByte(Bad, 2);
  AppendByte(Bad, 1);
  AppendByte(Bad, 0);
  Raised := False;
  try
    Imports := ParseWasmImports(Bad);
    Imports.Free;
  except
    on E: Exception do
    begin
      Raised := True;
      WriteLn(StdErr, 'empty import vector fixture: ', E.Message);
    end;
  end;
  Check(not Raised, 'an empty import vector is accepted', Failures);

  Declared := TStringList.Create;
  Observed := TStringList.Create;
  Unexpected := TStringList.Create;
  Missing := TStringList.Create;
  try
    Declared.Sorted := True;
    Observed.Sorted := True;
    Unexpected.Sorted := True;
    Missing.Sorted := True;
    Declared.Add('wasi_snapshot_preview1.fd_write');
    Check(not CompareImports(Declared, Observed, True, Unexpected, Missing),
      'exact empty module cannot pass a non-empty declaration', Failures);
    Check((Missing.Count = 1) and
      (Missing[0] = 'wasi_snapshot_preview1.fd_write'),
      'exact comparison reports a missing import', Failures);
    Observed.Add('wasi_snapshot_preview1.fd_write');
    Observed.Add('env.fd_write');
    Check(not CompareImports(Declared, Observed, False, Unexpected, Missing),
      'undeclared full import fails', Failures);
    Check((Unexpected.Count = 1) and (Unexpected[0] = 'env.fd_write'),
      'comparison reports full unexpected namespace', Failures);
    ObservationText := BuildObservationReport('bazar.wasm', Observed);
    Check(Pos('NOT_VERIFIED', ObservationText) > 0,
      'observation report never promotes imports to a profile verdict', Failures);
    Check(Pos('capability_authorized', ObservationText) > 0,
      'observation report explicitly denies capability authorization', Failures);
    Check(Pos('wasi_snapshot_preview1.fd_write', ObservationText) > 0,
      'observation report preserves exact import names', Failures);
  finally
    Missing.Free;
    Unexpected.Free;
    Observed.Free;
    Declared.Free;
  end;
  if Failures = 0 then
    WriteLn('wsm_wasi_imports selftest: all checks passed')
  else
    WriteLn(StdErr, 'wsm_wasi_imports selftest: ', Failures, ' failure(s)');
  Result := Failures;
end;

procedure Usage;
begin
  WriteLn(StdErr, 'usage: wsm-wasi-imports --module FILE --name MODULE --manifest FILE [--exact]');
  WriteLn(StdErr, '       wsm-wasi-imports --module FILE --observe');
  WriteLn(StdErr, '       wsm-wasi-imports --selftest');
end;

var
  ModulePath, ModuleName, ManifestPath, Report, ErrorText, Option: string;
  Exact, Observe, ManifestProvided: Boolean;
  I, ExitCode: Integer;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);

  ModulePath := '';
  ModuleName := '';
  ManifestPath := 'wasi-capabilities.json';
  Exact := False;
  Observe := False;
  ManifestProvided := False;
  I := 1;
  while I <= ParamCount do
  begin
    Option := ParamStr(I);
    if Option = '--observe' then
    begin
      Observe := True;
      Inc(I);
    end
    else if Option = '--exact' then
    begin
      Exact := True;
      Inc(I);
    end
    else if (Option = '--module') or (Option = '--name') or
            (Option = '--manifest') then
    begin
      if I = ParamCount then
      begin
        Usage;
        Halt(2);
      end;
      if Option = '--module' then ModulePath := ParamStr(I + 1)
      else if Option = '--name' then ModuleName := ParamStr(I + 1)
      else
      begin
        ManifestPath := ParamStr(I + 1);
        ManifestProvided := True;
      end;
      Inc(I, 2);
    end
    else
    begin
      Usage;
      Halt(2);
    end;
  end;
  if Observe then
  begin
    if (ModulePath = '') or (ModuleName <> '') or Exact or ManifestProvided then
    begin
      Usage;
      Halt(2);
    end;
    ExitCode := ObserveModule(ModulePath, Report, ErrorText);
  end
  else
  begin
    if (ModulePath = '') or (ModuleName = '') or (ManifestPath = '') then
    begin
      Usage;
      Halt(2);
    end;
    ExitCode := AuditModule(ModulePath, ManifestPath, ModuleName, Exact, Report, ErrorText);
  end;
  if Report <> '' then
    WriteLn(Report);
  if ErrorText <> '' then
    WriteLn(StdErr, 'wsm-wasi-imports: ', ErrorText);
  Halt(ExitCode);
end.
