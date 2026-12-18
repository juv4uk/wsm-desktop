{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_nar: кодування рядка в NAR — 8 байтів довжини молодшим
  байтом уперед, самі байти, добивання нулями до межі 8. }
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

procedure TestBytewiseOrder;
var
  A, B: RawByteString;
  TypedLeft, TypedRight: TKoi8UString;
  I: LongInt;
begin
  { Перевірити всі сусідні значення байта в обох напрямках, а не лише
    українські якорі. CP_NONE робить призначення байтів явним: це не текст. }
  SetLength(A, 1);
  SetLength(B, 1);
  SetCodePage(A, CP_NONE, False);
  SetCodePage(B, CP_NONE, False);
  for I := 0 to 254 do
  begin
    A[1] := AnsiChar(I);
    B[1] := AnsiChar(I + 1);
    Check(ByteLess(A, B) < 0,
      'байтовий порядок зростає для ' + IntToStr(I) + '/' + IntToStr(I + 1));
    Check(ByteLess(B, A) > 0,
      'байтовий порядок спадає для ' + IntToStr(I + 1) + '/' + IntToStr(I));
  end;

  A[1] := AnsiChar($A4);
  B[1] := AnsiChar($A4);
  Check(ByteLess(A, B) = 0, 'однакові байти мають однаковий порядок');

  { За однакового префікса коротший NAR token має сортуватися першим. }
  SetLength(B, 2);
  B[1] := AnsiChar($A4);
  B[2] := #0;
  Check(ByteLess(A, B) < 0, 'коротший байтовий префікс іде першим');
  Check(ByteLess(B, A) > 0, 'довший байтовий рядок іде після префікса');

  { RawByteString-параметри мають приймати типізований CP21866 без
    проміжного перетворення в системну сторінку процесу. }
  SetLength(TypedLeft, 1);
  SetLength(TypedRight, 1);
  TypedLeft[1] := AnsiChar($A4);
  TypedRight[1] := AnsiChar($A6);
  Check(StringCodePage(TypedLeft) = 21866,
    'тестовий рядок зберігає CP21866');
  Check(ByteLess(TypedLeft, TypedRight) < 0,
    'RawByteString-компаратор зберігає порядок сирих байтів KOI8-U');
end;

begin
  Failures := 0;
  TestKoi8UBytePreservation;
  TestBytewiseOrder;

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

  WriteLn('bazar_nar selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
