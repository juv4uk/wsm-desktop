{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Потокове читання одного .zst frame через системну libzstd.
  Немає shell, зовнішнього процесу або Python. На WASI модуль чесно
  повертає "недоступно": WASI не має права завантажувати host-бібліотеки.
}
unit bazar_zstd;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils;

type
  EZstd = class(Exception);

const
  { Стеля захищає від архіву-бомби. 64 GiB більше за очікуваний розмір
    звичайного системного пакета; caller може задати нижчу межу. }
  ZstdDefaultMaxOutputBytes: QWord = QWord(64) * 1024 * 1024 * 1024;

function ZstdAvailable: Boolean;
procedure ZstdDecompressStream(InputStream, OutputStream: TStream;
  MaxOutputBytes: QWord);
procedure ZstdDecompressFile(const InputPath, OutputPath: string;
  MaxOutputBytes: QWord);

implementation

{$IFNDEF WSM_WASI}
uses
  DynLibs
  {$IFDEF UNIX}, BaseUnix{$ENDIF};
{$ENDIF}

{$IFNDEF WSM_WASI}
type
  TZstdSize = SizeUInt;

  TZstdInBuffer = record
    Src: Pointer;
    Size: TZstdSize;
    Pos: TZstdSize;
  end;
  PZstdInBuffer = ^TZstdInBuffer;

  TZstdOutBuffer = record
    Dst: Pointer;
    Size: TZstdSize;
    Pos: TZstdSize;
  end;
  PZstdOutBuffer = ^TZstdOutBuffer;

  TZstdCreateDStream = function: Pointer; cdecl;
  TZstdFreeDStream = function(Stream: Pointer): TZstdSize; cdecl;
  TZstdInitDStream = function(Stream: Pointer): TZstdSize; cdecl;
  TZstdDecompressStream = function(Stream: Pointer; OutputBuffer: PZstdOutBuffer;
    InputBuffer: PZstdInBuffer): TZstdSize; cdecl;
  TZstdIsError = function(Code: TZstdSize): Cardinal; cdecl;
  TZstdGetErrorName = function(Code: TZstdSize): PAnsiChar; cdecl;

var
  ZstdHandle: TLibHandle = NilHandle;
  ZstdSymbolsReady: Boolean = False;
  ZstdCreateDStream: TZstdCreateDStream = nil;
  ZstdFreeDStream: TZstdFreeDStream = nil;
  ZstdInitDStream: TZstdInitDStream = nil;
  ZstdDecompress: TZstdDecompressStream = nil;
  ZstdIsError: TZstdIsError = nil;
  ZstdGetErrorName: TZstdGetErrorName = nil;

const
  ZstdInputBufferSize = 65536;
  ZstdOutputBufferSize = 65536;

function LoadZstd: Boolean;
const
  LibraryNames: array[0..5] of AnsiString = (
    'libzstd.so.1',
    'libzstd.so',
    'libzstd.dylib',
    'libzstd.1.dylib',
    'libzstd.dll',
    'zstd.dll'
  );
var
  I: Integer;
begin
  if ZstdSymbolsReady then
    Exit(True);

  for I := Low(LibraryNames) to High(LibraryNames) do
  begin
    ZstdHandle := DynLibs.LoadLibrary(LibraryNames[I]);
    if ZstdHandle <> NilHandle then
      Break;
  end;
  if ZstdHandle = NilHandle then
    Exit(False);

  Pointer(ZstdCreateDStream) := GetProcedureAddress(ZstdHandle, 'ZSTD_createDStream');
  Pointer(ZstdFreeDStream) := GetProcedureAddress(ZstdHandle, 'ZSTD_freeDStream');
  Pointer(ZstdInitDStream) := GetProcedureAddress(ZstdHandle, 'ZSTD_initDStream');
  Pointer(ZstdDecompress) := GetProcedureAddress(ZstdHandle, 'ZSTD_decompressStream');
  Pointer(ZstdIsError) := GetProcedureAddress(ZstdHandle, 'ZSTD_isError');
  Pointer(ZstdGetErrorName) := GetProcedureAddress(ZstdHandle, 'ZSTD_getErrorName');

  ZstdSymbolsReady := Assigned(ZstdCreateDStream) and
    Assigned(ZstdFreeDStream) and Assigned(ZstdInitDStream) and
    Assigned(ZstdDecompress) and Assigned(ZstdIsError) and
    Assigned(ZstdGetErrorName);
  if not ZstdSymbolsReady then
  begin
    DynLibs.FreeLibrary(ZstdHandle);
    ZstdHandle := NilHandle;
    Exit(False);
  end;
  Result := True;
end;

procedure CheckZstd(Code: TZstdSize; const Operation: string);
var
  Name: PAnsiChar;
begin
  if ZstdIsError(Code) = 0 then
    Exit;
  Name := ZstdGetErrorName(Code);
  if Name <> nil then
    raise EZstd.Create(Operation + ': ' + string(Name));
  raise EZstd.Create(Operation + ': невідома помилка libzstd');
end;

procedure RequireRegularZstdInput(const Path: string);
{$IFDEF UNIX}
var
  St: Stat;
{$ENDIF}
begin
{$IFDEF UNIX}
  if (fpLStat(Path, St) <> 0) or not fpS_ISREG(St.st_mode) then
    raise EZstd.Create('джерело .zst має бути звичайним файлом: ' + Path);
{$ELSE}
  if not FileExists(Path) or DirectoryExists(Path) then
    raise EZstd.Create('джерело .zst не є звичайним файлом: ' + Path);
{$ENDIF}
end;
{$ENDIF}

function ZstdAvailable: Boolean;
begin
{$IFDEF WSM_WASI}
  Result := False;
{$ELSE}
  Result := LoadZstd;
{$ENDIF}
end;

procedure ZstdDecompressStream(InputStream, OutputStream: TStream;
  MaxOutputBytes: QWord);
{$IFNDEF WSM_WASI}
var
  Decoder: Pointer;
  InputBytes: array[0..ZstdInputBufferSize - 1] of Byte;
  OutputBytes: array[0..ZstdOutputBufferSize - 1] of Byte;
  InputBuffer: TZstdInBuffer;
  OutputBuffer: TZstdOutBuffer;
  InputSize, InputPos: SizeInt;
  TotalOutput: QWord;
  Code: TZstdSize;
  InputEof, SawInput, Finished: Boolean;
  TrailingByte: Byte;
begin
  if InputStream = nil then
    raise EZstd.Create('не задано вхідний потік .zst');
  if OutputStream = nil then
    raise EZstd.Create('не задано вихідний потік для .zst');
  if not LoadZstd then
    raise EZstd.Create('libzstd не знайдено або бракує потрібних символів');

  Decoder := ZstdCreateDStream();
  if Decoder = nil then
    raise EZstd.Create('libzstd не створила декодерний потік');
  try
    CheckZstd(ZstdInitDStream(Decoder), 'ініціалізація Zstandard');

    InputSize := 0;
    InputPos := 0;
    TotalOutput := 0;
    InputEof := False;
    SawInput := False;
    Finished := False;

    while not Finished do
    begin
      if InputPos >= InputSize then
      begin
        if InputEof then
        begin
          if not SawInput then
            raise EZstd.Create('порожній файл: немає Zstandard frame');
          raise EZstd.Create('обрізаний Zstandard frame: бракує завершення');
        end;
        InputSize := InputStream.Read(InputBytes[0], SizeOf(InputBytes));
        InputPos := 0;
        if InputSize = 0 then
        begin
          InputEof := True;
          Continue;
        end;
        SawInput := True;
      end;

      InputBuffer.Src := @InputBytes[0];
      InputBuffer.Size := InputSize;
      InputBuffer.Pos := InputPos;
      OutputBuffer.Dst := @OutputBytes[0];
      OutputBuffer.Size := SizeOf(OutputBytes);
      OutputBuffer.Pos := 0;

      Code := ZstdDecompress(Decoder, @OutputBuffer, @InputBuffer);
      InputPos := InputBuffer.Pos;
      CheckZstd(Code, 'розпакування Zstandard');

      if OutputBuffer.Pos > 0 then
      begin
        if QWord(OutputBuffer.Pos) > MaxOutputBytes - TotalOutput then
          raise EZstd.CreateFmt(
            'розпакований NAR перевищує дозволену межу %d байтів',
            [MaxOutputBytes]);
        OutputStream.WriteBuffer(OutputBytes[0], OutputBuffer.Pos);
        Inc(TotalOutput, OutputBuffer.Pos);
      end;

      if Code = 0 then
      begin
        { Bazar приймає рівно один .zst frame. Додаткові байти або
          конкатеновані frames мають бути явно оформлені окремим форматом. }
        if InputPos < InputSize then
          raise EZstd.Create('після Zstandard frame виявлено зайві байти');
        if InputStream.Read(TrailingByte, 1) <> 0 then
          raise EZstd.Create('після Zstandard frame виявлено зайві дані');
        Finished := True;
      end
      else if InputEof and (InputPos >= InputSize) then
        raise EZstd.Create('обрізаний Zstandard frame: бракує завершення');
    end;
  finally
    ZstdFreeDStream(Decoder);
  end;
end;
{$ELSE}
begin
  if InputStream = nil then
    raise EZstd.Create('не задано вхідний потік .zst');
  if OutputStream = nil then
    raise EZstd.Create('не задано вихідний потік для .zst');
  raise EZstd.Create('розпакування .nar.zst недоступне в WASI');
end;
{$ENDIF}

procedure ZstdDecompressFile(const InputPath, OutputPath: string;
  MaxOutputBytes: QWord);
{$IFNDEF WSM_WASI}
var
  InputStream, OutputStream: TFileStream;
  Success: Boolean;
begin
  RequireRegularZstdInput(InputPath);
  if FileExists(OutputPath) or DirectoryExists(OutputPath) then
    raise EZstd.Create('файл призначення вже існує: ' + OutputPath);

  InputStream := nil;
  OutputStream := nil;
  Success := False;
  try
    InputStream := TFileStream.Create(InputPath, fmOpenRead or fmShareDenyWrite);
    OutputStream := TFileStream.Create(OutputPath, fmCreate);
    ZstdDecompressStream(InputStream, OutputStream, MaxOutputBytes);
    Success := True;
  finally
    OutputStream.Free;
    InputStream.Free;
    if not Success then
      DeleteFile(OutputPath);
  end;
end;
{$ELSE}
begin
  raise EZstd.Create('розпакування .nar.zst недоступне в WASI');
end;
{$ENDIF}

{$IFNDEF WSM_WASI}
finalization
  if ZstdHandle <> NilHandle then
    DynLibs.FreeLibrary(ZstdHandle);
{$ENDIF}

end.
