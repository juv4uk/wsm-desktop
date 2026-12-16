{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_nar: кодування рядка в NAR — 8 байтів довжини молодшим
  байтом уперед, самі байти, добивання нулями до межі 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_nar
{$IFDEF LINUX}
  , BaseUnix
{$ENDIF};

type
  TByteArray = array of Byte;

var
  Failures: LongInt;
  Stream: TMemoryStream;
  B: TByteArray;
  I: LongInt;
  AllZero, Refused: Boolean;
  TooLarge: string;
  ExtractRoot, ExtractTarget, ExtractedFile, ExtractedText: string;
  RealParent, LinkParent, LinkEscape: string;
  ExtractStream: TMemoryStream;
  ExtractedFileStream: TFileStream;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Encoded(const T: string): TByteArray;
var
  M: TMemoryStream;
begin
  Result := nil;
  M := TMemoryStream.Create;
  try
    PutStr(M, T);
    SetLength(Result, M.Size);
    if M.Size > 0 then
    begin
      M.Position := 0;
      M.ReadBuffer(Result[0], M.Size);
    end;
  finally
    M.Free;
  end;
end;

procedure PutFixtureU64(S: TStream; V: QWord);
var
  Bytes: array[0..7] of Byte;
  I: Integer;
begin
  for I := 0 to 7 do
  begin
    Bytes[I] := V and $FF;
    V := V shr 8;
  end;
  S.WriteBuffer(Bytes, SizeOf(Bytes));
end;

procedure PutFixturePad(S: TStream; Len: QWord);
var
  Zeros: array[0..7] of Byte;
  Count: Integer;
begin
  Count := Integer((8 - (Len and 7)) and 7);
  if Count > 0 then
  begin
    FillChar(Zeros, SizeOf(Zeros), 0);
    S.WriteBuffer(Zeros, Count);
  end;
end;

procedure BuildSingleFileNar(S: TStream);
var
  Data: array[0..1] of Byte;
begin
  PutStr(S, Magic);
  PutStr(S, '(');
  PutStr(S, 'type');
  PutStr(S, 'directory');
  PutStr(S, 'entry');
  PutStr(S, '(');
  PutStr(S, 'name');
  PutStr(S, 'payload.txt');
  PutStr(S, 'node');
  PutStr(S, '(');
  PutStr(S, 'type');
  PutStr(S, 'regular');
  PutStr(S, 'contents');
  PutFixtureU64(S, 2);
  Data[0] := Ord('o');
  Data[1] := Ord('k');
  S.WriteBuffer(Data, SizeOf(Data));
  PutFixturePad(S, 2);
  PutStr(S, ')');
  PutStr(S, ')');
  PutStr(S, ')');
end;

begin
  Failures := 0;

  { Межа токена перевіряється до запису будь-яких байтів у NAR. }
  Check(NarTokenLengthAllowed(0), 'нульова довжина токена дозволена');
  Check(NarTokenLengthAllowed(NarMaxToken), 'граничний токен 1 MiB дозволений');
  Check(not NarTokenLengthAllowed(QWord(NarMaxToken) + 1),
        'токен на один байт понад 1 MiB відхиляється');

  Stream := TMemoryStream.Create;
  try
    PutStr(Stream, StringOfChar('x', NarMaxToken));
    Check(Stream.Size = Int64(8) + NarMaxToken,
      'PutStr приймає рівно 1 MiB без додаткового padding');
  finally
    Stream.Free;
  end;

  TooLarge := StringOfChar('x', NarMaxToken + 1);
  Stream := TMemoryStream.Create;
  try
    Refused := False;
    try
      PutStr(Stream, TooLarge);
    except
      on ENar do
        Refused := True;
    end;
    Check(Refused, 'PutStr відхиляє токен понад 1 MiB');
    Check(Stream.Size = 0, 'відхилений токен не залишає часткового запису');
  finally
    Stream.Free;
  end;

  { 1. Порожній рядок — лише вісім байтів довжини, усі нулі. }
  B := Encoded('');
  Check(Length(B) = 8, 'порожній рядок кодується у 8 байтів');
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, 'довжина порожнього рядка — нулі');

  { 2. «abc»: довжина 3 молодшим байтом уперед, далі байти, далі 5 нулів. }
  B := Encoded('abc');
  Check(Length(B) = 16, '«abc» кодується у 16 байтів (8 + 3 + 5 добивання)');
  Check(B[0] = 3, 'перший байт — довжина 3');
  Check((B[1] = 0) and (B[7] = 0), 'старші байти довжини нульові');
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        'байти рядка на своєму місці');
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        'добивання нулями після рядка');

  { 3. Рядок, кратний восьми, не добивається. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, '«abcdefgh» кодується у 16 байтів без добивання');

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, 'перший байт — довжина 8');

  { 5. Рядок довжиною 9 дає 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, '«abcdefghi» кодується у 24 байти');
  Check(B[0] = 9, 'перший байт — довжина 9');

  { 6. Реальне розпакування пише файл відносно directory FD. }
  ExtractRoot := IncludeTrailingPathDelimiter(GetTempDir) +
    'bazar-nar-dirfd-' + IntToStr(GetTickCount64);
  Check(CreateDir(ExtractRoot), 'створено тимчасовий каталог NAR selftest');
  if DirectoryExists(ExtractRoot) then
  begin
    ExtractTarget := IncludeTrailingPathDelimiter(ExtractRoot) + 'unpacked';
    ExtractStream := TMemoryStream.Create;
    try
      BuildSingleFileNar(ExtractStream);
      ExtractStream.Position := 0;
      NarUnpack(ExtractStream, ExtractTarget);
      Check(DirectoryExists(ExtractTarget),
        'NAR directory створено відносно перевіреного parent FD');
      ExtractedFile := IncludeTrailingPathDelimiter(ExtractTarget) + 'payload.txt';
      Check(FileExists(ExtractedFile), 'звичайний NAR file створено');
      if FileExists(ExtractedFile) then
      begin
        ExtractedFileStream := TFileStream.Create(ExtractedFile, fmOpenRead);
        try
          SetLength(ExtractedText, ExtractedFileStream.Size);
          if ExtractedFileStream.Size > 0 then
            ExtractedFileStream.ReadBuffer(ExtractedText[1], ExtractedFileStream.Size);
          Check(ExtractedText = 'ok', 'байти файла NAR збережено точно');
        finally
          ExtractedFileStream.Free;
        end;
      end;

{$IFDEF LINUX}
      { A symlink in an ancestor component must be rejected before any payload
        entry is created in the target reached through that link. }
      RealParent := IncludeTrailingPathDelimiter(ExtractRoot) + 'real-parent';
      LinkParent := IncludeTrailingPathDelimiter(ExtractRoot) + 'link-parent';
      LinkEscape := IncludeTrailingPathDelimiter(RealParent) + 'escape';
      Check(CreateDir(RealParent), 'створено контрольний parent каталог');
      if DirectoryExists(RealParent) then
      begin
        Check(fpSymlink(PChar(RealParent), PChar(LinkParent)) = 0,
          'створено symlink-parent негативного тесту');
        if IsLink(LinkParent) then
        begin
          Refused := False;
          try
            ExtractStream.Position := 0;
            NarUnpack(ExtractStream,
              IncludeTrailingPathDelimiter(LinkParent) + 'escape');
          except
            on ENar do
              Refused := True;
          end;
          Check(Refused, 'symlink ancestor відхилено під час openat traversal');
          Check(not DirectoryExists(LinkEscape) and not FileExists(LinkEscape),
            'відмова на symlink ancestor не створює payload у цільовому каталозі');
        end;
      end;
{$ENDIF}
    finally
      ExtractStream.Free;
    end;
    RemoveTree(ExtractRoot);
  end;

    WriteLn('bazar_nar selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
