{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Native launcher for the embedded WSM WebAssembly/WASI implementation. }
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}
program wsm_wasi_run;
uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_wasm, vy_wasi, wsm_wasi_files;
type
  TStringVector = array of string;
procedure Fail(const MessageText: string; Code: LongInt);
begin
  WriteLn(StdErr, 'wsm-wasi-run: ', MessageText);
  Halt(Code);
end;
function ReadBinaryFile(const FileName: string): RawByteString;
var
  Stream: TFileStream;
  FileSize: Int64;
begin
  if not FileExists(FileName) then Fail('file not found: ' + FileName, 2);
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    FileSize := Stream.Size;
    if (FileSize < 0) or (FileSize > High(LongInt)) then Fail('file is too large: ' + FileName, 2);
    SetLength(Result, LongInt(FileSize));
    if FileSize > 0 then Stream.ReadBuffer(Result[1], LongInt(FileSize));
  finally
    Stream.Free;
  end;
end;
procedure WriteRaw(var Destination: Text; const Bytes: AnsiString);
var
  Written: LongInt;
begin
  if Bytes = '' then Exit;
  Written := FileWrite(TextRec(Destination).Handle, Bytes[1], Length(Bytes));
  if Written <> Length(Bytes) then Fail('could not write complete output stream', 74);
end;
var
  ModulePath, StdinPath, PreopenPath, Option: string;
  ModuleBytes, InputBytes: RawByteString;
  GuestArgs: TStringVector;
  Host: TWasiHost;
  Inst: TWasmInst;
  ErrorText: string;
  I, N: LongInt;
begin
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  ModulePath := ''; StdinPath := ''; PreopenPath := '';
  SetLength(GuestArgs, 0);
  I := 1;
  while I <= ParamCount do
  begin
    Option := ParamStr(I);
    if Option = '--help' then
    begin
      WriteLn(StdErr, 'Usage: wsm_wasi_run --module FILE [--stdin-file FILE] [--dir DIR] [--arg ARG ...]');
      Halt(0);
    end
    else if (Option = '--module') or (Option = '--stdin-file') or
            (Option = '--dir') or (Option = '--arg') then
    begin
      if I = ParamCount then Fail(Option + ' requires a value', 2);
      Inc(I);
      if Option = '--module' then ModulePath := ParamStr(I)
      else if Option = '--stdin-file' then StdinPath := ParamStr(I)
      else if Option = '--dir' then PreopenPath := ParamStr(I)
      else
      begin
        N := Length(GuestArgs);
        SetLength(GuestArgs, N + 1);
        GuestArgs[N] := ParamStr(I);
      end;
    end
    else
      Fail('unknown argument: ' + Option, 2);
    Inc(I);
  end;
  if ModulePath = '' then Fail('--module is required', 2);
  ModuleBytes := ReadBinaryFile(ModulePath);
  if ModuleBytes = '' then Fail('WASM module is empty: ' + ModulePath, 2);
  InputBytes := '';
  if StdinPath <> '' then InputBytes := ReadBinaryFile(StdinPath);
  Host := Default(TWasiHost);
  Host.StdinBytes := InputBytes;
  if (PreopenPath <> '') and not WasiHostGrantDir(Host, PreopenPath) then
    Fail('preopen is not a directory: ' + PreopenPath, 2);
  Inst := Default(TWasmInst);
  ErrorText := WasiRun(AnsiString(ModuleBytes), GuestArgs, 10000000, Inst, Host);
  WriteRaw(Output, Host.Out);
  WriteRaw(StdErr, Host.Err);
  WasiFilesCloseAll(Host.Files);
  if ErrorText <> '' then
  begin
    WriteLn(StdErr, 'wsm-wasi-run: ', ErrorText);
    Halt(1);
  end;
  if Host.ExitCode <> 0 then Halt(Host.ExitCode);
end.
