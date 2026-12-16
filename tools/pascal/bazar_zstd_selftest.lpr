{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{$mode objfpc}{$H+}{$Q-}{$R-}
program bazar_zstd_selftest;

{$IFDEF WSM_WASI}
begin
  WriteLn('пропуск: libzstd недоступна у WASI-оточенні');
  Halt(0);
end.
{$ELSE}

uses
  SysUtils, Classes, DynLibs, bazar_zstd, bazar_nar, bazar_sha256;

type
  TZstdCompressBound = function(SourceSize: SizeUInt): SizeUInt; cdecl;
  TZstdCompress = function(Dest: Pointer; DestCapacity: SizeUInt;
    Source: Pointer; SourceSize: SizeUInt; CompressionLevel: Integer): SizeUInt; cdecl;
  TZstdIsError = function(Code: SizeUInt): Cardinal; cdecl;
  TZstdGetErrorName = function(Code: SizeUInt): PChar; cdecl;

var
  Failures: Integer;

procedure Check(const Condition: Boolean; const Name: string);
begin
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL  ', Name);
  end;
end;

function LoadCompressApi(out Handle: TLibHandle;
  out CompressBound: TZstdCompressBound; out Compress: TZstdCompress;
  out IsError: TZstdIsError; out GetErrorName: TZstdGetErrorName): Boolean;
{$IFDEF WINDOWS}
const
  Libraries: array[0..1] of string = ('libzstd.dll', 'zstd.dll');
{$ELSE}
{$IFDEF DARWIN}
const
  Libraries: array[0..1] of string = ('libzstd.1.dylib', 'libzstd.dylib');
{$ELSE}
const
  Libraries: array[0..1] of string = ('libzstd.so.1', 'libzstd.so');
{$ENDIF}
{$ENDIF}
var
  I: Integer;
begin
  Handle := 0;
  CompressBound := nil;
  Compress := nil;
  IsError := nil;
  GetErrorName := nil;
  for I := Low(Libraries) to High(Libraries) do
  begin
    Handle := LoadLibrary(Libraries[I]);
    if Handle <> 0 then
      Break;
  end;
  if Handle = 0 then
    Exit(False);
  CompressBound := TZstdCompressBound(
    GetProcedureAddress(Handle, 'ZSTD_compressBound'));
  Compress := TZstdCompress(GetProcedureAddress(Handle, 'ZSTD_compress'));
  IsError := TZstdIsError(GetProcedureAddress(Handle, 'ZSTD_isError'));
  GetErrorName := TZstdGetErrorName(
    GetProcedureAddress(Handle, 'ZSTD_getErrorName'));
  Result := Assigned(CompressBound) and Assigned(Compress) and
    Assigned(IsError) and Assigned(GetErrorName);
  if not Result then
  begin
    UnloadLibrary(Handle);
    Handle := 0;
  end;
end;

function CompressBytes(const Source: TBytes; out Compressed: TBytes;
  out ErrorText: string): Boolean;
var
  Handle: TLibHandle;
  BoundFn: TZstdCompressBound;
  CompressFn: TZstdCompress;
  IsErrorFn: TZstdIsError;
  ErrorNameFn: TZstdGetErrorName;
  Bound, Written: SizeUInt;
begin
  Result := False;
  ErrorText := '';
  Compressed := nil;
  Handle := 0;
  if not LoadCompressApi(Handle, BoundFn, CompressFn, IsErrorFn,
    ErrorNameFn) then
  begin
    ErrorText := 'libzstd compression ABI недоступний';
    Exit;
  end;
  try
    Bound := BoundFn(Length(Source));
    if (Bound = 0) or (Bound > High(SizeInt)) then
    begin
      ErrorText := 'ZSTD_compressBound повернув недопустимий розмір';
      Exit;
    end;
    SetLength(Compressed, SizeInt(Bound));
    if Length(Source) = 0 then
      Written := CompressFn(@Compressed[0], Bound, nil, 0, 3)
    else
      Written := CompressFn(@Compressed[0], Bound, @Source[0],
        Length(Source), 3);
    if IsErrorFn(Written) <> 0 then
    begin
      ErrorText := StrPas(ErrorNameFn(Written));
      Exit;
    end;
    if Written > Bound then
    begin
      ErrorText := 'ZSTD_compress повернув довжину понад capacity';
      Exit;
    end;
    SetLength(Compressed, SizeInt(Written));
    Result := True;
  finally
    UnloadLibrary(Handle);
  end;
end;

procedure WriteBytes(const Path: string; const Data: TBytes);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Data) > 0 then
      F.WriteBuffer(Data[0], Length(Data));
  finally
    F.Free;
  end;
end;

function ReadBytes(const Path: string): TBytes;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, SizeInt(F.Size));
    if F.Size > 0 then
      F.ReadBuffer(Result[0], SizeInt(F.Size));
  finally
    F.Free;
  end;
end;

function StreamHash(S: TStream): string;
begin
  S.Position := 0;
  Result := Sha256Stream(S);
  S.Position := 0;
end;

function FileHash(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Result := StreamHash(F);
  finally
    F.Free;
  end;
end;

function MakeTempRoot: string;
var
  I: Integer;
  Candidate: string;
begin
  Result := '';
  for I := 0 to 999 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir) +
      'bazar-zstd-selftest-' + IntToStr(GetProcessID);
    if I > 0 then
      Candidate := Candidate + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
    if not (DirectoryExists(Candidate) or FileExists(Candidate)) then
      raise Exception.Create('не вдалося зарезервувати тимчасову теку');
  end;
  raise Exception.Create('не знайдено вільної тимчасової теки');
end;

var
  Root, SourceDir, OriginalFile, CompressedFile, DecodedFile: string;
  TruncatedFile, CorruptFile, TooSmallFile, UnpackedDir, ExistingFile: string;
  Original, Compressed, Joined, Truncated: TBytes;
  RawNar, InputStream: TMemoryStream;
  OutputSize: QWord;
  ErrorText, HashBefore: string;
  Content: string;
  Sentinel: TBytes;
  I: Integer;
  Ok: Boolean;
begin
  Failures := 0;
  Root := MakeTempRoot;
  try
    SourceDir := IncludeTrailingPathDelimiter(Root) + 'source';
    ForceDirectories(SourceDir);
    OriginalFile := IncludeTrailingPathDelimiter(SourceDir) + 'readme.txt';
    Content := 'Bazar reads Guix NAR.zst with FPC.';
    with TFileStream.Create(OriginalFile, fmCreate) do
    try
      WriteBuffer(Content[1], Length(Content));
    finally
      Free;
    end;

    RawNar := TMemoryStream.Create;
    try
      NarPack(SourceDir, RawNar);
      SetLength(Original, SizeInt(RawNar.Size));
      RawNar.Position := 0;
      RawNar.ReadBuffer(Original[0], Length(Original));
      HashBefore := StreamHash(RawNar);
    finally
      RawNar.Free;
    end;

    Ok := CompressBytes(Original, Compressed, ErrorText);
    Check(Ok, 'libzstd створює тестовий Zstandard frame');
    if not Ok then
    begin
      WriteLn('      ', ErrorText);
      Halt(1);
    end;

    CompressedFile := IncludeTrailingPathDelimiter(Root) + 'demo.nar.zst';
    DecodedFile := IncludeTrailingPathDelimiter(Root) + 'decoded.nar';
    WriteBytes(CompressedFile, Compressed);
    Ok := ZstdDecompressFile(CompressedFile, DecodedFile,
      QWord(Length(Original)), OutputSize, ErrorText);
    Check(Ok and (OutputSize = QWord(Length(Original))) and
      (FileHash(DecodedFile) = HashBefore),
      'потокове розпакування відновлює точні NAR-байти');
    if not Ok then
      WriteLn('      ', ErrorText);

    if FileExists(DecodedFile) then
    begin
      InputStream := TMemoryStream.Create;
      try
        InputStream.LoadFromFile(DecodedFile);
        UnpackedDir := IncludeTrailingPathDelimiter(Root) + 'unpacked';
        NarUnpack(InputStream, UnpackedDir);
        Check(NarHash(UnpackedDir) = HashBefore,
          'розпакований NAR зберігає точний вміст дерева');
      finally
        InputStream.Free;
      end;
    end
    else
      Check(False, 'розпакований NAR зберігає точний вміст дерева');

    TooSmallFile := IncludeTrailingPathDelimiter(Root) + 'too-small.nar';
    Ok := ZstdDecompressFile(CompressedFile, TooSmallFile,
      QWord(Length(Original)) - 1, OutputSize, ErrorText);
    Check((not Ok) and (not FileExists(TooSmallFile)) and (OutputSize = 0),
      'ліміт NarSize відхиляє надмірний output і прибирає partial file');

    TruncatedFile := IncludeTrailingPathDelimiter(Root) + 'truncated.nar.zst';
    SetLength(Truncated, Length(Compressed) - 1);
    Move(Compressed[0], Truncated[0], Length(Truncated));
    WriteBytes(TruncatedFile, Truncated);
    TooSmallFile := IncludeTrailingPathDelimiter(Root) + 'truncated.nar';
    Ok := ZstdDecompressFile(TruncatedFile, TooSmallFile,
      QWord(Length(Original)), OutputSize, ErrorText);
    Check((not Ok) and (not FileExists(TooSmallFile)),
      'обірваний Zstandard frame відхиляється без partial file');

    CorruptFile := IncludeTrailingPathDelimiter(Root) + 'corrupt.nar.zst';
    Joined := Copy(Compressed, 0, Length(Compressed));
    Joined[0] := Joined[0] xor $FF;
    WriteBytes(CorruptFile, Joined);
    TooSmallFile := IncludeTrailingPathDelimiter(Root) + 'corrupt.nar';
    Ok := ZstdDecompressFile(CorruptFile, TooSmallFile,
      QWord(Length(Original)), OutputSize, ErrorText);
    Check((not Ok) and (not FileExists(TooSmallFile)),
      'невідомий frame descriptor відхиляється без partial file');

    { Bazar's .nar.zst representation is one frame, with no trailing payload. }
    Joined := Copy(Compressed, 0, Length(Compressed));
    SetLength(Joined, Length(Joined) + 1);
    Joined[High(Joined)] := 0;
    CompressedFile := IncludeTrailingPathDelimiter(Root) + 'trailing.nar.zst';
    DecodedFile := IncludeTrailingPathDelimiter(Root) + 'trailing.nar';
    WriteBytes(CompressedFile, Joined);
    Ok := ZstdDecompressFile(CompressedFile, DecodedFile,
      QWord(Length(Original)), OutputSize, ErrorText);
    Check((not Ok) and (not FileExists(DecodedFile)),
      'сторонні байти після frame відхиляються');

    { Two complete frames are not one .nar.zst archive. }
    SetLength(Joined, Length(Compressed) * 2);
    Move(Compressed[0], Joined[0], Length(Compressed));
    Move(Compressed[0], Joined[Length(Compressed)], Length(Compressed));
    CompressedFile := IncludeTrailingPathDelimiter(Root) + 'two-frames.nar.zst';
    TooSmallFile := IncludeTrailingPathDelimiter(Root) + 'two-frames.nar';
    WriteBytes(CompressedFile, Joined);
    Ok := ZstdDecompressFile(CompressedFile, TooSmallFile,
      QWord(Length(Original)) * 2, OutputSize, ErrorText);
    Check((not Ok) and (not FileExists(TooSmallFile)),
      'другий завершений frame відхиляється як сторонній хвіст');

    ExistingFile := IncludeTrailingPathDelimiter(Root) + 'existing.nar';
    SetLength(Sentinel, 3);
    Sentinel[0] := 1; Sentinel[1] := 2; Sentinel[2] := 3;
    WriteBytes(ExistingFile, Sentinel);
    Ok := ZstdDecompressFile(CompressedFile, ExistingFile,
      QWord(Length(Original)), OutputSize, ErrorText);
    Check((not Ok) and (Length(ReadBytes(ExistingFile)) = 3),
      'декомпресор не перезаписує наявний файл');
  finally
    RemoveTree(Root);
  end;

  WriteLn('bazar_zstd selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.

{$ENDIF}
