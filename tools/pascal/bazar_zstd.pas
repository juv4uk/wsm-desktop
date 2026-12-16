{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Потокове читання стандартних Zstandard frames для Bazar.

  Використовує ABI libzstd через DynLibs: жодного Python, shell, зовнішнього
  процесу чи link-time залежності. Вихід обмежує NarSize із локального narinfo.
  Підтримує послідовні frames; обірваний frame і сторонні байти відхиляє.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit bazar_zstd;

interface

const
  { Hard ceiling even when narinfo is absent or unsigned. }
  ZstdMaximumOutputBytes = QWord(64) * 1024 * 1024 * 1024;

function ZstdDecompressFile(const InputPath, OutputPath: string;
  MaxOutputBytes: QWord; out OutputBytes: QWord;
  out ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar
{$IFNDEF WSM_WASI}
  , DynLibs
{$ENDIF};

{$IFNDEF WSM_WASI}

type
  TZstdInBuffer = record
    Src: Pointer;
    Size: SizeUInt;
    Pos: SizeUInt;
  end;

  TZstdOutBuffer = record
    Dst: Pointer;
    Size: SizeUInt;
    Pos: SizeUInt;
  end;

  TZstdCreateDStream = function: Pointer; cdecl;
  TZstdFreeDStream = function(DStream: Pointer): SizeUInt; cdecl;
  TZstdInitDStream = function(DStream: Pointer): SizeUInt; cdecl;
  TZstdDecompressStream = function(DStream: Pointer;
    var Output: TZstdOutBuffer; var Input: TZstdInBuffer): SizeUInt; cdecl;
  TZstdIsError = function(Code: SizeUInt): Cardinal; cdecl;
  TZstdGetErrorName = function(Code: SizeUInt): PChar; cdecl;

  TZstdApi = record
    Handle: TLibHandle;
    CreateDStream: TZstdCreateDStream;
    FreeDStream: TZstdFreeDStream;
    InitDStream: TZstdInitDStream;
    DecompressStream: TZstdDecompressStream;
    IsError: TZstdIsError;
    GetErrorName: TZstdGetErrorName;
  end;

const
  ZstdBufferSize = 65536;

type
  TZstdBuffer = array[0..ZstdBufferSize - 1] of Byte;

function LoadZstdApi(out Api: TZstdApi; out ErrorText: string): Boolean;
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
  FillChar(Api, SizeOf(Api), 0);
  ErrorText := '';
  Result := False;

  for I := Low(Libraries) to High(Libraries) do
  begin
    Api.Handle := LoadLibrary(Libraries[I]);
    if Api.Handle <> 0 then
      Break;
  end;
  if Api.Handle = 0 then
  begin
    ErrorText := 'не знайдено libzstd (потрібна runtime-бібліотека libzstd)';
    Exit;
  end;

  Api.CreateDStream := TZstdCreateDStream(
    GetProcedureAddress(Api.Handle, 'ZSTD_createDStream'));
  Api.FreeDStream := TZstdFreeDStream(
    GetProcedureAddress(Api.Handle, 'ZSTD_freeDStream'));
  Api.InitDStream := TZstdInitDStream(
    GetProcedureAddress(Api.Handle, 'ZSTD_initDStream'));
  Api.DecompressStream := TZstdDecompressStream(
    GetProcedureAddress(Api.Handle, 'ZSTD_decompressStream'));
  Api.IsError := TZstdIsError(
    GetProcedureAddress(Api.Handle, 'ZSTD_isError'));
  Api.GetErrorName := TZstdGetErrorName(
    GetProcedureAddress(Api.Handle, 'ZSTD_getErrorName'));

  if not Assigned(Api.CreateDStream) or
     not Assigned(Api.FreeDStream) or
     not Assigned(Api.InitDStream) or
     not Assigned(Api.DecompressStream) or
     not Assigned(Api.IsError) or
     not Assigned(Api.GetErrorName) then
  begin
    ErrorText := 'libzstd не надає повний streaming ABI';
    UnloadLibrary(Api.Handle);
    FillChar(Api, SizeOf(Api), 0);
    Exit;
  end;
  Result := True;
end;

function ZstdErrorName(const Api: TZstdApi; Code: SizeUInt): string;
var
  P: PChar;
begin
  P := Api.GetErrorName(Code);
  if P = nil then
    Result := 'невідома помилка libzstd'
  else
    Result := StrPas(P);
end;

function ZstdDecompressFile(const InputPath, OutputPath: string;
  MaxOutputBytes: QWord; out OutputBytes: QWord;
  out ErrorText: string): Boolean;
var
  Api: TZstdApi;
  InFile, OutFile: TFileStream;
  DStream: Pointer;
  InputBytes, OutputBytesBuffer: TZstdBuffer;
  InputBuffer: TZstdInBuffer;
  OutputBuffer: TZstdOutBuffer;
  InputSize, InputPos, BeforeInputPos, Produced: SizeUInt;
  ReadCount: LongInt;
  TrailingByte: Byte;
  Code, InitCode, LastHint: SizeUInt;
  EndOfInput, CompleteFrame, OutputCreated: Boolean;
  ExpandedInputPath, ExpandedOutputPath: string;
begin
  Result := False;
  OutputBytes := 0;
  ErrorText := '';
  FillChar(Api, SizeOf(Api), 0);
  DStream := nil;
  InFile := nil;
  OutFile := nil;
  OutputCreated := False;

  if InputPath = '' then
  begin
    ErrorText := 'не задано шлях до .nar.zst';
    Exit;
  end;
  if OutputPath = '' then
  begin
    ErrorText := 'не задано шлях для розпакованого NAR';
    Exit;
  end;
  if MaxOutputBytes = 0 then
  begin
    ErrorText := 'NarSize має бути більшим за нуль';
    Exit;
  end;
  if MaxOutputBytes > ZstdMaximumOutputBytes then
    MaxOutputBytes := ZstdMaximumOutputBytes;
  if MaxOutputBytes > QWord(High(Int64)) then
  begin
    ErrorText := 'NarSize перевищує межу потоків FPC';
    Exit;
  end;
  if not IsRegularFile(InputPath) then
  begin
    ErrorText := 'вхідний .nar.zst має бути звичайним файлом без symlink';
    Exit;
  end;
  ExpandedInputPath := ExpandFileName(InputPath);
  ExpandedOutputPath := ExpandFileName(OutputPath);
  if ExpandedInputPath = ExpandedOutputPath then
  begin
    ErrorText := 'вхідний та вихідний шляхи збігаються';
    Exit;
  end;
  if PathExistsNoFollow(OutputPath) then
  begin
    ErrorText := 'вихідний шлях уже існує; перезапис заборонено';
    Exit;
  end;

  try
    try
      if not LoadZstdApi(Api, ErrorText) then
        Exit;

    InFile := TFileStream.Create(InputPath, fmOpenRead or fmShareDenyWrite);
    if InFile.Size <= 0 then
    begin
      ErrorText := 'порожній файл не є Zstandard frame';
      Exit;
    end;

    DStream := Api.CreateDStream();
    if DStream = nil then
    begin
      ErrorText := 'libzstd не створила decompression stream';
      Exit;
    end;
    InitCode := Api.InitDStream(DStream);
    if Api.IsError(InitCode) <> 0 then
    begin
      ErrorText := 'ZSTD_initDStream: ' + ZstdErrorName(Api, InitCode);
      Exit;
    end;

    OutFile := TFileStream.Create(OutputPath, fmCreate);
    OutputCreated := True;
    InputSize := 0;
    InputPos := 0;
    EndOfInput := False;
    CompleteFrame := False;
    LastHint := 1;

    while True do
    begin
      if InputPos >= InputSize then
      begin
        if EndOfInput then
          Break;
        ReadCount := InFile.Read(InputBytes[0], SizeOf(InputBytes));
        if ReadCount <= 0 then
        begin
          EndOfInput := True;
          Continue;
        end;
        InputSize := SizeUInt(ReadCount);
        InputPos := 0;
      end;

      InputBuffer.Src := @InputBytes[0];
      InputBuffer.Size := InputSize;
      InputBuffer.Pos := InputPos;
      OutputBuffer.Dst := @OutputBytesBuffer[0];
      OutputBuffer.Size := SizeOf(OutputBytesBuffer);
      OutputBuffer.Pos := 0;
      BeforeInputPos := InputBuffer.Pos;

      Code := Api.DecompressStream(DStream, OutputBuffer, InputBuffer);
      InputPos := InputBuffer.Pos;
      if Api.IsError(Code) <> 0 then
      begin
        ErrorText := 'помилка Zstandard frame: ' + ZstdErrorName(Api, Code);
        Exit;
      end;

      Produced := OutputBuffer.Pos;
      if Produced > 0 then
      begin
        if (OutputBytes > MaxOutputBytes) or
           (QWord(Produced) > MaxOutputBytes - OutputBytes) then
        begin
          ErrorText := 'розпакований NAR перевищив NarSize з narinfo';
          Exit;
        end;
        OutFile.WriteBuffer(OutputBytesBuffer[0], LongInt(Produced));
        Inc(OutputBytes, QWord(Produced));
      end;

      LastHint := Code;
      if Code = 0 then
      begin
        CompleteFrame := True;
        { Один .nar.zst — рівно один frame. Не допускаємо прихованих
          додаткових frames або стороннього хвоста після NAR. }
        if InputPos < InputSize then
        begin
          ErrorText := 'після Zstandard frame виявлено зайві байти';
          Exit;
        end;
        if InFile.Read(TrailingByte, 1) > 0 then
        begin
          ErrorText := 'після Zstandard frame виявлено зайві дані';
          Exit;
        end;
        LastHint := 0;
        Break;
      end;

      if (InputBuffer.Pos = BeforeInputPos) and (Produced = 0) then
      begin
        if InputPos >= InputSize then
          Continue;
        ErrorText := 'libzstd не просунула decompression stream';
        Exit;
      end;
    end;

    if not CompleteFrame then
    begin
      ErrorText := 'файл не містить завершеного Zstandard frame';
      Exit;
    end;
    if LastHint <> 0 then
    begin
      ErrorText := 'Zstandard frame обірвано до завершення';
      Exit;
    end;
    Result := True;
    except
      on E: Exception do
      begin
        ErrorText := E.Message;
        Result := False;
      end;
    end;
  finally
    if OutFile <> nil then
      FreeAndNil(OutFile);
    if InFile <> nil then
      FreeAndNil(InFile);
    if DStream <> nil then
      Api.FreeDStream(DStream);
    if Api.Handle <> 0 then
      UnloadLibrary(Api.Handle);
    if not Result then
    begin
      OutputBytes := 0;
      if OutputCreated and PathExistsNoFollow(OutputPath) then
        DeleteFile(OutputPath);
    end;
  end;
end;

{$ELSE}

function ZstdDecompressFile(const InputPath, OutputPath: string;
  MaxOutputBytes: QWord; out OutputBytes: QWord;
  out ErrorText: string): Boolean;
begin
  OutputBytes := 0;
  ErrorText := 'читання .nar.zst недоступне у WASI-оточенні';
  Result := False;
end;

{$ENDIF}

end.
