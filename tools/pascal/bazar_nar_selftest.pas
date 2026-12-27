{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест bazar_nar: кодування рядка в NAR - 8 байтів довжини молодшим
  байтом уперед, самі байти, добивання нулями до межі 8. }
program bazar_nar_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_nar, cwstring, wsm_utf8_locale;

type
  TByteArray = array of Byte;

var
  Failures: LongInt;
  Stream: TMemoryStream;
  B: TByteArray;
  I: LongInt;
  AllZero, Refused: Boolean;
  TooLarge, PutErr: string;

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
  PutErr: string;
begin
  Result := nil;
  M := TMemoryStream.Create;
  try
    PutStr(M, T, PutErr);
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


procedure TestByteOrder;
var
  LeftByte, RightByte: RawByteString;
begin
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
    'NAR byte ordering places A4 before A6');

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

procedure CreateTextFile(const Directory, Name, Content: RawByteString);
var
  F: TFileStream;
begin
  F := TFileStream.Create(JoinRawPath(Directory, Name), fmCreate);
  try
    if Length(Content) > 0 then
      F.WriteBuffer(Content[1], Length(Content));
  finally
    F.Free;
  end;
end;

function ReadFileAsUnicode(const Directory, Name: RawByteString): UnicodeString;
var
  Text: RawByteString;
  F: TFileStream;
begin
  F := TFileStream.Create(JoinRawPath(Directory, Name),
    fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
  SetCodePage(Text, CP_UTF8, False);
  Result := UTF8Decode(Text);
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
  Names: array[0..3] of RawByteString;
  Payload: RawByteString;
  HashA, HashB: string;
  Archive: TMemoryStream;
  Index: LongInt;
  ReadText: UnicodeString;
  HashErr, NarErr: string;
begin
  { This exercises the real file-system and NAR runtime with UTF-8 file names
    and contents: the archive must keep every byte. }
  TempRoot := RawByteString(IncludeTrailingPathDelimiter(GetTempDir) +
    'wsm-utf8-nar-' + IntToStr(GetTickCount64));
  SetCodePage(TempRoot, CP_NONE, False);
  RootA := JoinRawPath(TempRoot, 'a');
  RootB := JoinRawPath(TempRoot, 'b');
  UnpackedRoot := JoinRawPath(TempRoot, 'unpacked');

  Names[0] := 'є';
  Names[1] := 'і';
  Names[2] := 'Є';
  Names[3] := 'І';
  Payload := 'Привіт';
  for Index := 0 to High(Names) do
    SetCodePage(Names[Index], CP_NONE, False);
  SetCodePage(Payload, CP_NONE, False);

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
      CreateTextFile(RootA, Names[Index], Payload);
    for Index := High(Names) downto 0 do
      CreateTextFile(RootB, Names[Index], Payload);

    HashA := NarHash(RootA, HashErr);
    HashB := NarHash(RootB, HashErr);
    Check((HashA <> '') and (HashA = HashB),
      'NAR runtime gives the same archive hash for opposite filename creation orders');

    Archive := TMemoryStream.Create;
    try
      if not NarPack(RootA, Archive, NarErr) then
        raise Exception.Create('NarPack: ' + NarErr);
      Archive.Position := 0;
      if not NarUnpack(Archive, UnpackedRoot, NarErr) then
        raise Exception.Create('NarUnpack: ' + NarErr);
    finally
      Archive.Free;
    end;

    for Index := 0 to High(Names) do
    begin
      ReadText := ReadFileAsUnicode(UnpackedRoot, Names[Index]);
      Check(IsExpectedPrivit(ReadText),
        'NAR pack/unpack restores UTF-8 file name and Ukrainian text at index ' +
        IntToStr(Index));
    end;
  finally
    if DirectoryExists(TempRoot) then
      RemoveTree(TempRoot);
  end;
end;

procedure TestNameRule;
const
  { Ті самі 12 імен, що й у спільній таблиці
    ecosystem/scripts/spilne/nar-imena.tsv: одне правило, дві мови. }
  Accepted: array[0..5] of string = (
    'readme.txt', 'історія.txt', '.gitignore', 'file:stream', 'CON', 'name.');
  Rejected: array[0..5] of string = (
    '', '.', '..', 'a/b', 'a\b', 'a'#0'b');
var
  I: LongInt;
  Refused: Boolean;
  NameErr: string;
begin
  for I := 0 to High(Accepted) do
  begin
    Refused := not CheckName(Accepted[I], NameErr);
    Check(not Refused, 'CheckName приймає дозволене ім''я «' + Accepted[I] + '»');
  end;
  for I := 0 to High(Rejected) do
  begin
    Refused := not CheckName(Rejected[I], NameErr);
    Check(Refused, 'CheckName відхиляє недопустиме ім''я, вирок ' + IntToStr(I));
  end;
end;

begin
  Failures := 0;
  TestByteOrder;
  TestNameRule;
  TestNarRuntimeRoundTrip;

  { Межа токена перевіряється до запису будь-яких байтів у NAR. }
  Check(NarTokenLengthAllowed(0), 'нульова довжина токена дозволена');
  Check(NarTokenLengthAllowed(NarMaxToken), 'граничний токен 1 MiB дозволений');
  Check(not NarTokenLengthAllowed(QWord(NarMaxToken) + 1),
        'токен на один байт понад 1 MiB відхиляється');

  Stream := TMemoryStream.Create;
  try
    PutStr(Stream, StringOfChar('x', NarMaxToken), PutErr);
    Check(Stream.Size = Int64(8) + NarMaxToken,
      'PutStr приймає рівно 1 MiB без додаткового padding');
  finally
    Stream.Free;
  end;

  TooLarge := StringOfChar('x', NarMaxToken + 1);
  Stream := TMemoryStream.Create;
  try
    Refused := not PutStr(Stream, TooLarge, PutErr);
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
