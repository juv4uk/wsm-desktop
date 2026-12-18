{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_nar: кодування рядка в NAR - 8 байт╕в довжини молодшим
  байтом уперед, сам╕ байти, добивання нулями до меж╕ 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_nar, fpwidestring, cpkoi8_u;

type
  TKoi8UString = type AnsiString(21866);
  TByteArray = array of Byte;

var
  Failures: LongInt;
  Stream: TMemoryStream;
  B: TByteArray;
  I: LongInt;
  AllZero, Refused: Boolean;
  TooLarge: string;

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

function JoinRawPath(const Directory, Name: RawByteString): RawByteString;
begin
  Result := Directory;
  if (Result <> '') and (Result[Length(Result)] <> PathDelim) then
    Result := Result + PathDelim;
  Result := Result + Name;
  SetCodePage(Result, CP_NONE, False);
end;

procedure CreateKoi8UFile(const Directory: string;
  const Name, Content: TKoi8UString);
var
  RawDirectory, RawName, Path: RawByteString;
  F: TFileStream;
begin
  RawDirectory := Directory;
  SetCodePage(RawDirectory, CP_NONE, False);
  RawName := Name;
  SetCodePage(RawName, CP_NONE, False);
  Path := JoinRawPath(RawDirectory, RawName);
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Content) > 0 then
      F.WriteBuffer(Content[1], Length(Content));
  finally
    F.Free;
  end;
end;

function ReadKoi8UFileAsUnicode(const Directory: string;
  const Name: TKoi8UString): UnicodeString;
var
  RawDirectory, RawName, Path: RawByteString;
  Content: TKoi8UString;
  F: TFileStream;
begin
  RawDirectory := Directory;
  SetCodePage(RawDirectory, CP_NONE, False);
  RawName := Name;
  SetCodePage(RawName, CP_NONE, False);
  Path := JoinRawPath(RawDirectory, RawName);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Content, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Content[1], F.Size);
  finally
    F.Free;
  end;
  Result := UnicodeString(Content);
end;

function IsExpectedPrivit(const Value: UnicodeString): Boolean;
const
  Expected: array[0..5] of Word =
    ($041F, $0440, $0438, $0432, $0456, $0442);
var
  Index: LongInt;
begin
  Result := Length(Value) = Length(Expected);
  if not Result then
    Exit;
  for Index := 0 to High(Expected) do
    if Ord(Value[Index + 1]) <> Expected[Index] then
    begin
      Result := False;
      Exit;
    end;
end;

procedure TestNarRuntimeRoundTrip;
var
  TempRoot, RootA, RootB, UnpackedRoot: string;
  Names: array[0..3] of TKoi8UString;
  Payload: TKoi8UString;
  HashA, HashB: string;
  Archive: TMemoryStream;
  Index: LongInt;
  ReadText: UnicodeString;
begin
  SetMultiByteConversionCodePage(21866);
  SetMultiByteFileSystemCodePage(21866);
  TempRoot := IncludeTrailingPathDelimiter(GetTempDir) +
    'wsm-koi8u-nar-' + IntToStr(GetTickCount64);
  RootA := IncludeTrailingPathDelimiter(TempRoot) + 'a';
  RootB := IncludeTrailingPathDelimiter(TempRoot) + 'b';
  UnpackedRoot := IncludeTrailingPathDelimiter(TempRoot) + 'unpacked';

  for Index := 0 to High(Names) do
    SetLength(Names[Index], 1);
  Names[0][1] := AnsiChar($A4);
  Names[1][1] := AnsiChar($A6);
  Names[2][1] := AnsiChar($B4);
  Names[3][1] := AnsiChar($B6);

  SetLength(Payload, 6);
  Payload[1] := AnsiChar($F0);
  Payload[2] := AnsiChar($D2);
  Payload[3] := AnsiChar($C9);
  Payload[4] := AnsiChar($D7);
  Payload[5] := AnsiChar($A6);
  Payload[6] := AnsiChar($D4);

  try
    if not CreateDir(TempRoot) then
      raise Exception.Create('cannot create NAR test root');
    if not CreateDir(RootA) then
      raise Exception.Create('cannot create first NAR test tree');
    if not CreateDir(RootB) then
      raise Exception.Create('cannot create second NAR test tree');

    for Index := 0 to High(Names) do
      CreateKoi8UFile(RootA, Names[Index], Payload);
    for Index := High(Names) downto 0 do
      CreateKoi8UFile(RootB, Names[Index], Payload);

    HashA := NarHash(RootA);
    HashB := NarHash(RootB);
    Check((HashA <> '') and (HashA = HashB),
      'NAR hash is stable for reversed KOI8-U filename creation order');

    Archive := TMemoryStream.Create;
    try
      NarPack(RootA, Archive);
      Archive.Position := 0;
      NarUnpack(Archive, UnpackedRoot);
    finally
      Archive.Free;
    end;

    for Index := 0 to High(Names) do
    begin
      ReadText := ReadKoi8UFileAsUnicode(UnpackedRoot, Names[Index]);
      Check(IsExpectedPrivit(ReadText),
        'NAR restores KOI8-U filename and Ukrainian payload');
    end;
  finally
    if DirectoryExists(TempRoot) then
      RemoveTree(TempRoot);
  end;
end;

begin
  Failures := 0;
  TestNarRuntimeRoundTrip;

  { Межа токена перев╕ря╓ться до запису будь-яких байт╕в у NAR. }
  Check(NarTokenLengthAllowed(0), 'нульова довжина токена дозволена');
  Check(NarTokenLengthAllowed(NarMaxToken), 'граничний токен 1 MiB дозволений');
  Check(not NarTokenLengthAllowed(QWord(NarMaxToken) + 1),
        'токен на один байт понад 1 MiB в╕дхиля╓ться');

  Stream := TMemoryStream.Create;
  try
    PutStr(Stream, StringOfChar('x', NarMaxToken));
    Check(Stream.Size = Int64(8) + NarMaxToken,
      'PutStr прийма╓ р╕вно 1 MiB без додаткового padding');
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
    Check(Refused, 'PutStr в╕дхиля╓ токен понад 1 MiB');
    Check(Stream.Size = 0, 'в╕дхилений токен не залиша╓ часткового запису');
  finally
    Stream.Free;
  end;

  { 1. Порожн╕й рядок - лише в╕с╕м байт╕в довжини, ус╕ нул╕. }
  B := Encoded('');
  Check(Length(B) = 8, 'порожн╕й рядок коду╓ться у 8 байт╕в');
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, 'довжина порожнього рядка - нул╕');

  { 2. ~abc~: довжина 3 молодшим байтом уперед, дал╕ байти, дал╕ 5 нул╕в. }
  B := Encoded('abc');
  Check(Length(B) = 16, '~abc~ коду╓ться у 16 байт╕в (8 + 3 + 5 добивання)');
  Check(B[0] = 3, 'перший байт - довжина 3');
  Check((B[1] = 0) and (B[7] = 0), 'старш╕ байти довжини нульов╕');
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        'байти рядка на сво╓му м╕сц╕');
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        'добивання нулями п╕сля рядка');

  { 3. Рядок, кратний восьми, не добива╓ться. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, '~abcdefgh~ коду╓ться у 16 байт╕в без добивання');

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, 'перший байт - довжина 8');

  { 5. Рядок довжиною 9 да╓ 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, '~abcdefghi~ коду╓ться у 24 байти');
  Check(B[0] = 9, 'перший байт - довжина 9');

  WriteLn('bazar_nar selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
