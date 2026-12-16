{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест потокового декодера .zst. Тест створює frame через системну
  libzstd, а перевіряє потокове розпакування Bazar: round-trip,
  обрізаний frame, зайві байти та межу розпакованого розміру.
}
program bazar_zstd_selftest;

{$mode objfpc}{$H+}

{$IFNDEF WSM_WASI}
uses
  SysUtils, Classes, DynLibs, bazar_zstd;

type
  TZstdSize = SizeUInt;
  TZstdCompressBound = function(SourceSize: TZstdSize): TZstdSize; cdecl;
  TZstdCompress = function(Destination: Pointer; DestinationCapacity: TZstdSize;
    Source: Pointer; SourceSize: TZstdSize; CompressionLevel: LongInt): TZstdSize; cdecl;
  TZstdIsError = function(Code: TZstdSize): Cardinal; cdecl;
  TZstdGetErrorName = function(Code: TZstdSize): PAnsiChar; cdecl;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Passed: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Passed then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name, ' ', Detail);
  end;
end;

function OpenZstdForTest(out Handle: TLibHandle;
  out CompressBound: TZstdCompressBound;
  out Compress: TZstdCompress;
  out IsError: TZstdIsError;
  out GetErrorName: TZstdGetErrorName): Boolean;
const
  Names: array[0..5] of AnsiString = (
    'libzstd.so.1', 'libzstd.so', 'libzstd.dylib',
    'libzstd.1.dylib', 'libzstd.dll', 'zstd.dll');
var
  I: Integer;
begin
  Handle := NilHandle;
  CompressBound := nil;
  Compress := nil;
  IsError := nil;
  GetErrorName := nil;
  for I := Low(Names) to High(Names) do
  begin
    Handle := DynLibs.LoadLibrary(Names[I]);
    if Handle <> NilHandle then
      Break;
  end;
  if Handle = NilHandle then
    Exit(False);
  Pointer(CompressBound) := GetProcedureAddress(Handle, 'ZSTD_compressBound');
  Pointer(Compress) := GetProcedureAddress(Handle, 'ZSTD_compress');
  Pointer(IsError) := GetProcedureAddress(Handle, 'ZSTD_isError');
  Pointer(GetErrorName) := GetProcedureAddress(Handle, 'ZSTD_getErrorName');
  Result := Assigned(CompressBound) and Assigned(Compress) and
    Assigned(IsError) and Assigned(GetErrorName);
  if not Result then
  begin
    DynLibs.FreeLibrary(Handle);
    Handle := NilHandle;
  end;
end;

function MakeFrame(const Source: RawByteString;
  CompressBound: TZstdCompressBound; Compress: TZstdCompress;
  IsError: TZstdIsError; GetErrorName: TZstdGetErrorName): RawByteString;
var
  Capacity, Written: TZstdSize;
  ErrorName: PAnsiChar;
  SourcePointer: Pointer;
begin
  Capacity := CompressBound(Length(Source));
  SetLength(Result, Capacity);
  SourcePointer := nil;
  if Source <> '' then
    SourcePointer := @Source[1];
  Written := Compress(@Result[1], Capacity, SourcePointer, Length(Source), 3);
  if IsError(Written) <> 0 then
  begin
    ErrorName := GetErrorName(Written);
    if ErrorName = nil then
      raise Exception.Create('ZSTD_compress failed');
    raise Exception.Create('ZSTD_compress: ' + string(ErrorName));
  end;
  SetLength(Result, Written);
end;

function DecompressString(const Frame: RawByteString; MaxBytes: QWord): RawByteString;
var
  InputStream, OutputStream: TMemoryStream;
begin
  InputStream := TMemoryStream.Create;
  OutputStream := TMemoryStream.Create;
  try
    if Length(Frame) > 0 then
      InputStream.WriteBuffer(Frame[1], Length(Frame));
    InputStream.Position := 0;
    ZstdDecompressStream(InputStream, OutputStream, MaxBytes);
    SetLength(Result, OutputStream.Size);
    OutputStream.Position := 0;
    if OutputStream.Size > 0 then
      OutputStream.ReadBuffer(Result[1], OutputStream.Size);
  finally
    OutputStream.Free;
    InputStream.Free;
  end;
end;

function RejectsFrame(const Frame: RawByteString; MaxBytes: QWord): Boolean;
begin
  Result := False;
  try
    DecompressString(Frame, MaxBytes);
  except
    on E: EZstd do
      Result := True;
  end;
end;

var
  Handle: TLibHandle;
  CompressBound: TZstdCompressBound;
  Compress: TZstdCompress;
  IsError: TZstdIsError;
  GetErrorName: TZstdGetErrorName;
  Source, Frame, Actual, Truncated, Trailing: RawByteString;
begin
  WriteLn('bazar_zstd selftest');
  Check('libzstd is available', ZstdAvailable);

  if not OpenZstdForTest(Handle, CompressBound, Compress, IsError, GetErrorName) then
  begin
    Check('test compressor symbols are available', False);
    Halt(1);
  end;
  try
    Source := StringOfChar('N', 131072) +
      'nar archive bytes: (' + #10 + 'type' + #10 + 'directory' + #10 + ')';
    Frame := MakeFrame(Source, CompressBound, Compress, IsError, GetErrorName);
    Actual := DecompressString(Frame, Length(Source));
    Check('stream round-trip preserves every byte', Actual = Source);
    Check('compressed frame is smaller than repeated source',
      Length(Frame) < Length(Source));

    Truncated := Copy(Frame, 1, Length(Frame) - 1);
    Check('truncated frame is rejected', RejectsFrame(Truncated, High(QWord)));

    Trailing := Frame + #0;
    Check('trailing bytes are rejected', RejectsFrame(Trailing, High(QWord)));

    Check('decompression size limit is enforced',
      RejectsFrame(Frame, Length(Source) - 1));

    Check('empty input is rejected as a missing frame',
      RejectsFrame('', High(QWord)));
  finally
    DynLibs.FreeLibrary(Handle);
  end;

  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('BAZAR_ZSTD_SELFTEST_OK');
end;
{$ELSE}
uses
  SysUtils;
begin
  WriteLn('bazar_zstd selftest: host library test skipped on WASI');
end;
{$ENDIF}
