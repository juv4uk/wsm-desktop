{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

program wsm_wasi_files_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
uses
  SysUtils, Classes, vy_wasm, vy_wasi, wsm_wasi_files,
  fpwidestring, cpkoi8_u;

const
  Koi8uCodePage = 21866;
  UkrainianUpper: array[0..32] of Word = (
    $0410, $0411, $0412, $0413, $0490, $0414, $0415, $0404, $0416,
    $0417, $0418, $0406, $0407, $0419, $041A, $041B, $041C, $041D,
    $041E, $041F, $0420, $0421, $0422, $0423, $0424, $0425, $0426,
    $0427, $0428, $0429, $042C, $042E, $042F);
  UkrainianLower: array[0..32] of Word = (
    $0430, $0431, $0432, $0433, $0491, $0434, $0435, $0454, $0436,
    $0437, $0438, $0456, $0457, $0439, $043A, $043B, $043C, $043D,
    $043E, $043F, $0440, $0441, $0442, $0443, $0444, $0445, $0446,
    $0447, $0448, $0449, $044C, $044E, $044F);

type
  TKoi8UString = type AnsiString(21866);

var
  F: TWasiFiles;
  H: TWasiHost;
  Inst: TWasmInst;
  Fails, Checks: LongInt;
  Fd, N: LongInt;
  D: RawByteString;
  ReadRaw, NRead: AnsiString;
  RawText: RawByteString;
  Root, ErrText, FileName: string;
  T: TStringList;
  Stream: TFileStream;
  Utf8Title: UTF8String;
  OriginalTitle, DecodedTitle: UnicodeString;
  Koi8Title, ReadTitle: TKoi8UString;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function BuildUkrainianTitle: UnicodeString;
var
  I, Offset: LongInt;
begin
  SetLength(Result, Length(UkrainianUpper) + 3 + Length(UkrainianLower));
  for I := 0 to High(UkrainianUpper) do
    Result[I + 1] := WideChar(UkrainianUpper[I]);
  Offset := Length(UkrainianUpper) + 1;
  Result[Offset] := ' ';
  Result[Offset + 1] := '/';
  Result[Offset + 2] := ' ';
  Inc(Offset, 3);
  for I := 0 to High(UkrainianLower) do
    Result[Offset + I] := WideChar(UkrainianLower[I]);
end;

function Hx(const S: string): AnsiString;
var
  K, V, N: LongInt;
  C: Char;
begin
  Result := '';
  V := 0;
  N := 0;
  for K := 1 to Length(S) do
  begin
    C := S[K];
    case C of
      '0'..'9': V := V * 16 + Ord(C) - 48;
      'A'..'F': V := V * 16 + Ord(C) - 55;
      'a'..'f': V := V * 16 + Ord(C) - 87;
    else
      Continue;
    end;
    Inc(N);
    if N = 2 then
    begin
      Result := Result + Char(V);
      V := 0;
      N := 0;
    end;
  end;
end;

function HexDwordLE(V: LongWord): string;
var
  K: LongInt;
begin
  Result := '';
  for K := 0 to 3 do
    Result := Result + IntToHex((V shr (K * 8)) and $FF, 2) + ' ';
end;

function DecodeLe32(const S: AnsiString): LongWord;
begin
  Result := 0;
  if Length(S) <> 4 then Exit;
  Result := LongWord(Byte(S[1])) or
    (LongWord(Byte(S[2])) shl 8) or
    (LongWord(Byte(S[3])) shl 16) or
    (LongWord(Byte(S[4])) shl 24);
end;

function Koi8uReadModule(TextLength: LongInt): AnsiString;
const
  WasiModule = '77 61 73 69 5F 73 6E 61 70 73 68 6F 74 5F ' +
    '70 72 65 76 69 65 77 31 ';
begin
  { Guest _start calls fd_read(3, iov@0, 1, nread@16), then proc_exit(0).
    The iovec points at guest memory 32 and requests the title length. }
  Result :=
    Hx('00 61 73 6D 01 00 00 00 ' +
       '01 10 03 ' +
       '60 04 7F 7F 7F 7F 01 7F ' +
       '60 01 7F 00 ' +
       '60 00 00 ' +
       '02 45 02 ' +
       '16 ' + WasiModule + '07 66 64 5F 72 65 61 64 00 00 ' +
       '16 ' + WasiModule + '09 70 72 6F 63 5F 65 78 69 74 00 01 ' +
       '03 02 01 02 ' +
       '05 03 01 00 01 ' +
       '07 13 02 06 5F 73 74 61 72 74 00 02 ' +
       '06 6D 65 6D 6F 72 79 02 00 ' +
       '0A 13 01 11 ' +
       '00 ' +
       '41 03 41 00 41 01 41 10 10 00 1A ' +
       '41 00 10 01 0B ' +
       '0B 0E 01 00 41 00 0B 08 20 00 00 00 ' +
       HexDwordLE(LongWord(TextLength)));
end;

begin
  Fails := 0;
  Checks := 0;
  Root := '/tmp/wsm-files-test';
  ForceDirectories(Root);

  { The Pascal source uses the KOI8-U codepage contract. The test fixture
    is built from Unicode scalar values, then encoded by the stock FPC RTL. }
  OriginalTitle := BuildUkrainianTitle;
  Utf8Title := UTF8Encode(OriginalTitle);
  SetMultiByteConversionCodePage(Koi8uCodePage);
  Koi8Title := OriginalTitle;
  Check('FPC creates CP21866 string', StringCodePage(Koi8Title) = Koi8uCodePage);
  Check('one byte per Ukrainian letter',
    Length(Koi8Title) = Length(OriginalTitle));
  Check('KOI8-U uses fewer bytes than UTF-8',
    Length(Koi8Title) < Length(Utf8Title));
  WriteLn(Format('Text size: UTF-8=%d bytes; KOI8-U=%d bytes; saved=%d bytes',
    [Length(Utf8Title), Length(Koi8Title),
     Length(Utf8Title) - Length(Koi8Title)]));
  Check('explicit UTF-8 boundary round-trips semantically',
    UnicodeString(Utf8Title) = OriginalTitle);

  FileName := IncludeTrailingPathDelimiter(Root) + 'ukrainian.txt';
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    Stream.WriteBuffer(Koi8Title[1], Length(Koi8Title));
  finally
    Stream.Free;
  end;

  { Execute guest WASM code: it reads the KOI8-U file through WASI fd_read. }
  H := Default(TWasiHost);
  Check('host grants file capability', WasiHostGrantDir(H, Root));
  Fd := WasiFileOpen(H.Files, 'ukrainian.txt');
  Check('guest file descriptor is open', Fd >= 3);
  ErrText := WasiRun(Koi8uReadModule(Length(Koi8Title)), [], 10000, Inst, H);
  Check('WASM guest executes fd_read without trap', ErrText = '');
  Check('WASM guest exits with code zero', H.Exited and (H.ExitCode = 0));
  Check('fd_read reports the full symbol count',
    WasmMemRead(Inst, 16, 4, NRead) and
    (DecodeLe32(NRead) = LongWord(Length(Koi8Title))));

  { Decode the bytes delivered to guest memory with the official FPC mapping. }
  Check('guest memory is readable after execution',
    WasmMemRead(Inst, 32, Length(Koi8Title), ReadRaw));
  RawText := ReadRaw;
  SetCodePage(RawText, Koi8uCodePage, False);
  ReadTitle := RawText;
  DecodedTitle := UnicodeString(ReadTitle);
  Check('FPC restores the complete Ukrainian alphabet',
    DecodedTitle = OriginalTitle);
  Check('UTF-8 export boundary preserves the text',
    UTF8Encode(DecodedTitle) = Utf8Title);

  Check('guest descriptor closes', WasiFileClose(H.Files, Fd) = 0);
  WasiFilesCloseAll(H.Files);

  { Preserve the existing file-table and sandbox behavior checks. }
  T := TStringList.Create;
  T.Text := 'hello' + #10;
  T.SaveToFile(Root + '/a.txt');
  T.Free;

  WasiFilesInit(F, Root);
  WriteLn('== WASI file table ==');

  Fd := WasiFileOpen(F, 'a.txt');
  Check('open descriptor is active', WasiFileIsOpen(F, Fd));
  Check('open returns descriptor at least three', Fd >= 3);
  N := WasiFileRead(F, Fd, 100, D);
  Check('read returns six bytes', N = 6);
  Check('read returns expected text', D = 'hello' + #10);
  Check('reading at EOF returns zero', WasiFileRead(F, Fd, 100, D) = 0);
  Check('seek to zero succeeds', WasiFileSeek(F, Fd, 0, 0) = 0);
  Check('read after seek returns data', WasiFileRead(F, Fd, 100, D) = 6);
  Check('close succeeds', WasiFileClose(F, Fd) = 0);
  Check('read after close fails', WasiFileRead(F, Fd, 10, D) < 0);
  Check('closed descriptor is no longer open', not WasiFileIsOpen(F, Fd));

  Check('path traversal is refused', WasiFileOpen(F, '../etc/passwd') < 0);
  Check('absolute path is refused', WasiFileOpen(F, '/etc/passwd') < 0);
  Check('missing file is refused', WasiFileOpen(F, 'nope.txt') < 0);

  WasiFilesCloseAll(F);

  { Default() clears managed fields before the table is reused. }
  F := Default(TWasiFiles);
  Check('uninitialized table refuses open', WasiFileOpen(F, 'a.txt') < 0);
  Check('uninitialized table refuses read', WasiFileRead(F, 3, 10, D) < 0);

  H := Default(TWasiHost);
  Check('host grants an existing directory', WasiHostGrantDir(H, Root));
  Check('granted root is stored', H.Files.Root = Root);
  Check('host refuses a missing directory',
    not WasiHostGrantDir(H, Root + '/nope'));

  H := Default(TWasiHost);
  H.Files.Root := '/tmp/wsm-missing-root-xyz';
  Check('missing root does not grant path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('missing root does not grant fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  H.Files.Root := Root;
  Check('written root without init does not grant path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('written root without init does not grant fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('explicit grant initializes capability', WasiHostGrantDir(H, Root));
  Check('initialized root is recognized', WasiFilesHasRoot(H.Files));
  Check('granted root enables path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') >= 0);
  Check('granted root enables fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') >= 0);

  WriteLn;
  WriteLn(Format('Checks: %d; failures: %d', [Checks, Fails]));
  if Fails <> 0 then
    Halt(1);
  WriteLn('RESULT: PASS');
end.
