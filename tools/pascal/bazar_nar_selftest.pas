{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест bazar_nar: кодування рядка в NAR - 8 байтів довжини молодшим
  байтом уперед, самі байти, добивання нулями до межі 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_nar, fpwidestring, cpkoi8_u, cwstring, wsm_utf8_locale;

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


procedure TestKoi8UBytePreservation;
const
  Koi8UCodePage = 21866;
  Utf8CodePage = 65001;
  ExpectedBytes: array[0..7] of Byte =
    ($A4, $A6, $A7, $AD, $B4, $B6, $B7, $BD);
  ExpectedCodePoints: array[0..7] of Word =
    ($0454, $0456, $0457, $0491, $0404, $0406, $0407, $0490);
var
  Payload, RoundTrip: TKoi8UString;
  RawBytes, LeftByte, RightByte: RawByteString;
  Utf8Bytes: UTF8String;
  UnicodeText, UnicodeFromUtf8: UnicodeString;
  M: TMemoryStream;
  Data: array[0..15] of Byte;
  Index: LongInt;
  SameBytes: Boolean;
begin
  { Select the standard FPC conversion code page explicitly; do not use host locale. }
  SetMultiByteConversionCodePage(Koi8UCodePage);

  { Use the registered FPC RTL mapping, not a local KOI8-U table. }
  SetLength(Payload, Length(ExpectedBytes));
  for Index := 0 to High(ExpectedBytes) do
    Payload[Index + 1] := AnsiChar(ExpectedBytes[Index]);
  Check(StringCodePage(Payload) = Koi8UCodePage,
    'KOI8-U typed string retains FPC codepage 21866');

  UnicodeText := UnicodeString(Payload);
  Check(Length(UnicodeText) = Length(ExpectedCodePoints),
    'FPC fpwidestring decodes all eight KOI8-U anchor bytes');
  if Length(UnicodeText) = Length(ExpectedCodePoints) then
    for Index := 0 to High(ExpectedCodePoints) do
      Check(Ord(UnicodeText[Index + 1]) = ExpectedCodePoints[Index],
        'FPC KOI8-U mapping at anchor byte ' + IntToStr(ExpectedBytes[Index]));

  Utf8Bytes := Payload;
  Check(StringCodePage(Utf8Bytes) = Utf8CodePage,
    'FPC conversion marks boundary output as UTF-8');
  UnicodeFromUtf8 := Utf8Bytes;
  Check(UnicodeFromUtf8 = UnicodeText,
    'KOI8-U to UTF-8 boundary preserves the same Unicode text');

  RoundTrip := Utf8Bytes;
  Check(StringCodePage(RoundTrip) = Koi8UCodePage,
    'FPC conversion returns the explicit KOI8-U codepage');
  Check(Length(RoundTrip) = Length(ExpectedBytes),
    'FPC Unicode round-trip restores all eight source bytes');
  SameBytes := Length(RoundTrip) = Length(ExpectedBytes);
  if SameBytes then
    for Index := 0 to High(ExpectedBytes) do
      if Ord(RoundTrip[Index + 1]) <> ExpectedBytes[Index] then
        SameBytes := False;
  Check(SameBytes, 'FPC cpkoi8_u round-trip restores A4/A6/A7/AD and B4/B6/B7/BD');

  { NAR is a byte-framed archive: mark the already-converted bytes opaque
    before writing, so PutStr must preserve them without another conversion. }
  RawBytes := RoundTrip;
  SetCodePage(RawBytes, CP_NONE, False);
  M := TMemoryStream.Create;
  try
    PutStr(M, RawBytes);
    Check(M.Size = 16, 'KOI8-U 8-byte token keeps its exact NAR framing');
    if M.Size = 16 then
    begin
      M.Position := 0;
      M.ReadBuffer(Data[0], SizeOf(Data));
      Check(Data[0] = 8, 'KOI8-U token length is encoded as eight bytes');
      for Index := 1 to 7 do
        Check(Data[Index] = 0, 'KOI8-U token length has zero high bytes');
      SameBytes := True;
      for Index := 0 to 7 do
        if Data[Index + 8] <> ExpectedBytes[Index] then
          SameBytes := False;
      Check(SameBytes, 'NAR writes all KOI8-U anchor bytes unchanged');
    end;
  finally
    M.Free;
  end;

  { NAR directory entries are ordered by their original bytes, not locale. }
  LeftByte := #$80;
  RightByte := #$A4;
  SetCodePage(LeftByte, CP_NONE, False);
  SetCodePage(RightByte, CP_NONE, False);
  Check(ByteLess(LeftByte, RightByte) < 0,
    'NAR byte ordering places 80 before A4 independent of locale');

  LeftByte := #$A4;
  RightByte := #$A6;
  SetCodePage(LeftByte, CP_NONE, False);
  SetCodePage(RightByte, CP_NONE, False);
  Check(ByteLess(LeftByte, RightByte) < 0,
    'NAR byte ordering preserves KOI8-U A4 before A6');

  LeftByte := #$BD;
  RightByte := #$80;
  SetCodePage(LeftByte, CP_NONE, False);
  SetCodePage(RightByte, CP_NONE, False);
  Check(ByteLess(LeftByte, RightByte) > 0,
    'NAR byte ordering places BD after 80');
end;

function JoinRawPath(const Directory, Name: RawByteString): RawByteString;
begin
  Result := Directory;
  if (Result <> '') and (Result[Length(Result)] <> PathDelim) then
    Result := Result + PathDelim;
  Result := Result + Name;
  SetCodePage(Result, CP_NONE, False);
end;

procedure CreateKoi8UFile(const Directory: RawByteString;
  const Name, Content: TKoi8UString);
var
  RawName, Path: RawByteString;
  F: TFileStream;
begin
  RawName := Name;
  SetCodePage(RawName, CP_NONE, False);
  Path := JoinRawPath(Directory, RawName);
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Content) > 0 then
      F.WriteBuffer(Content[1], Length(Content));
  finally
    F.Free;
  end;
end;

function ReadKoi8UFileAsUnicode(const Directory: RawByteString;
  const Name: TKoi8UString): UnicodeString;
var
  RawName, Path: RawByteString;
  Text: TKoi8UString;
  F: TFileStream;
begin
  RawName := Name;
  SetCodePage(RawName, CP_NONE, False);
  Path := JoinRawPath(Directory, RawName);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
  Result := UnicodeString(Text);
end;

function IsExpectedPrivit(const Value: UnicodeString): Boolean;
const
  ExpectedCodePoints: array[0..5] of Word =
    ($041F, $0440, $0438, $0432, $0456, $0442);
var
  Index: LongInt;
begin
  Result := Length(Value) = Length(ExpectedCodePoints);
  if not Result then
    Exit;
  for Index := 0 to High(ExpectedCodePoints) do
    if Ord(Value[Index + 1]) <> ExpectedCodePoints[Index] then
    begin
      Result := False;
      Exit;
    end;
end;

procedure TestNarRuntimeRoundTrip;
var
  TempRoot, RootA, RootB, UnpackedRoot: RawByteString;
  Names: array[0..3] of TKoi8UString;
  Payload: TKoi8UString;
  HashA, HashB: string;
  Archive: TMemoryStream;
  Index: LongInt;
  ReadText: UnicodeString;
begin
  { This exercises the real file-system and NAR runtime. The source names and
    file contents are KOI8-U; FPC's own RTL owns the conversion at this boundary. }
  SetMultiByteConversionCodePage(21866);
  SetMultiByteFileSystemCodePage(21866);
  SetMultiByteRTLFileSystemCodePage(21866);

  TempRoot := RawByteString(IncludeTrailingPathDelimiter(GetTempDir) +
    'wsm-koi8u-nar-' + IntToStr(GetTickCount64));
  SetCodePage(TempRoot, CP_NONE, False);
  RootA := JoinRawPath(TempRoot, 'a');
  RootB := JoinRawPath(TempRoot, 'b');
  UnpackedRoot := JoinRawPath(TempRoot, 'unpacked');

  for Index := 0 to High(Names) do
    SetLength(Names[Index], 1);
  Names[0][1] := AnsiChar($A4);  { є }
  Names[1][1] := AnsiChar($A6);  { і }
  Names[2][1] := AnsiChar($B4);  { Є }
  Names[3][1] := AnsiChar($B6);  { І }

  SetLength(Payload, 6);
  Payload[1] := AnsiChar($F0);
  Payload[2] := AnsiChar($D2);
  Payload[3] := AnsiChar($C9);
  Payload[4] := AnsiChar($D7);
  Payload[5] := AnsiChar($A6);
  Payload[6] := AnsiChar($D4);

  try
    if not CreateDir(TempRoot) then
      raise Exception.Create('не вдалося створити тимчасовий NAR тестовий каталог');
    if not CreateDir(RootA) then
      raise Exception.Create('не вдалося створити перший NAR тестовий каталог');
    if not CreateDir(RootB) then
      raise Exception.Create('не вдалося створити другий NAR тестовий каталог');

    { Те саме дерево створюється у протилежному порядку. NarHash мусить
      виконати однаковий результат через реальний PackNode/SortNames. }
    for Index := 0 to High(Names) do
      CreateKoi8UFile(RootA, Names[Index], Payload);
    for Index := High(Names) downto 0 do
      CreateKoi8UFile(RootB, Names[Index], Payload);

    HashA := NarHash(RootA);
    HashB := NarHash(RootB);
    Check((HashA <> '') and (HashA = HashB),
      'NAR runtime gives the same archive hash for opposite KOI8-U filename creation orders');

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
        'NAR pack/unpack restores KOI8-U file name and Ukrainian text at index ' +
        IntToStr(Index));
    end;
  finally
    if DirectoryExists(TempRoot) then
      RemoveTree(TempRoot);
  end;
end;

begin
  Failures := 0;
  TestKoi8UBytePreservation;
  TestNarRuntimeRoundTrip;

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

  { 1. Порожній рядок - лише вісім байтів довжини, усі нулі. }
  B := Encoded('');
  Check(Length(B) = 8, 'порожній рядок кодується у 8 байтів');
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, 'довжина порожнього рядка - нулі');

  { 2. "abc": довжина 3 молодшим байтом уперед, далі байти, далі 5 нулів. }
  B := Encoded('abc');
  Check(Length(B) = 16, '"abc" кодується у 16 байтів (8 + 3 + 5 добивання)');
  Check(B[0] = 3, 'перший байт - довжина 3');
  Check((B[1] = 0) and (B[7] = 0), 'старші байти довжини нульові');
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        'байти рядка на своєму місці');
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        'добивання нулями після рядка');

  { 3. Рядок, кратний восьми, не добивається. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, '"abcdefgh" кодується у 16 байтів без добивання');

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, 'перший байт - довжина 8');

  { 5. Рядок довжиною 9 дає 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, '"abcdefghi" кодується у 24 байти');
  Check(B[0] = 9, 'перший байт - довжина 9');

  WriteLn('bazar_nar selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
