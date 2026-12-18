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

begin
  Failures := 0;
  TestKoi8UBytePreservation;

  { Межа токена перев╕ря╓ться до запису будь-яких байт╕в у NAR. }
  Check(NarTokenLengthAllowed(0), #$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D4#$CF#$CB#$C5#$CE#$C1' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C1);
  Check(NarTokenLengthAllowed(NarMaxToken), #$C7#$D2#$C1#$CE#$C9#$DE#$CE#$C9#$CA' '#$D4#$CF#$CB#$C5#$CE' 1 MiB '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C9#$CA);
  Check(not NarTokenLengthAllowed(QWord(NarMaxToken) + 1),
        #$D4#$CF#$CB#$C5#$CE' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CA#$D4' '#$D0#$CF#$CE#$C1#$C4' 1 MiB '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1);

  Stream := TMemoryStream.Create;
  try
    PutStr(Stream, StringOfChar('x', NarMaxToken));
    Check(Stream.Size = Int64(8) + NarMaxToken,
      'PutStr '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' 1 MiB '#$C2#$C5#$DA' '#$C4#$CF#$C4#$C1#$D4#$CB#$CF#$D7#$CF#$C7#$CF' padding');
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
    Check(Refused, 'PutStr '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D4#$CF#$CB#$C5#$CE' '#$D0#$CF#$CE#$C1#$C4' 1 MiB');
    Check(Stream.Size = 0, #$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C9#$CA' '#$D4#$CF#$CB#$C5#$CE' '#$CE#$C5' '#$DA#$C1#$CC#$C9#$DB#$C1#$A4' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$CF#$C7#$CF' '#$DA#$C1#$D0#$C9#$D3#$D5);
  finally
    Stream.Free;
  end;

  { 1. Порожн╕й рядок - лише в╕с╕м байт╕в довжини, ус╕ нул╕. }
  B := Encoded('');
  Check(Length(B) = 8, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' 8 '#$C2#$C1#$CA#$D4#$A6#$D7);
  AllZero := True;
  for I := 0 to Length(B) - 1 do
    if B[I] <> 0 then
      AllZero := False;
  Check(AllZero, #$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1' '#$2D' '#$CE#$D5#$CC#$A6);

  { 2. "abc": довжина 3 молодшим байтом уперед, дал╕ байти, дал╕ 5 нул╕в. }
  B := Encoded('abc');
  Check(Length(B) = 16, #$22'abc'#$22' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' 16 '#$C2#$C1#$CA#$D4#$A6#$D7' (8 + 3 + 5 '#$C4#$CF#$C2#$C9#$D7#$C1#$CE#$CE#$D1')');
  Check(B[0] = 3, #$D0#$C5#$D2#$DB#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$2D' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' 3');
  Check((B[1] = 0) and (B[7] = 0), #$D3#$D4#$C1#$D2#$DB#$A6' '#$C2#$C1#$CA#$D4#$C9' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6);
  Check((B[8] = Ord('a')) and (B[9] = Ord('b')) and (B[10] = Ord('c')),
        #$C2#$C1#$CA#$D4#$C9' '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C1' '#$D3#$D7#$CF#$A4#$CD#$D5' '#$CD#$A6#$D3#$C3#$A6);
  Check((B[11] = 0) and (B[12] = 0) and (B[13] = 0) and (B[14] = 0) and (B[15] = 0),
        #$C4#$CF#$C2#$C9#$D7#$C1#$CE#$CE#$D1' '#$CE#$D5#$CC#$D1#$CD#$C9' '#$D0#$A6#$D3#$CC#$D1' '#$D2#$D1#$C4#$CB#$C1);

  { 3. Рядок, кратний восьми, не добива╓ться. }
  B := Encoded('abcdefgh');
  Check(Length(B) = 16, #$22'abcdefgh'#$22' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' 16 '#$C2#$C1#$CA#$D4#$A6#$D7' '#$C2#$C5#$DA' '#$C4#$CF#$C2#$C9#$D7#$C1#$CE#$CE#$D1);

  { 4. Довжина 8 записана молодшим байтом. }
  Check(B[0] = 8, #$D0#$C5#$D2#$DB#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$2D' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' 8');

  { 5. Рядок довжиною 9 да╓ 8 + 9 + 7 = 24 байти. }
  B := Encoded('abcdefghi');
  Check(Length(B) = 24, #$22'abcdefghi'#$22' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' 24 '#$C2#$C1#$CA#$D4#$C9);
  Check(B[0] = 9, #$D0#$C5#$D2#$DB#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$2D' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' 9');

  WriteLn('bazar_nar selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
