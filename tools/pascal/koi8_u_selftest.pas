{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8_u_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  charset,
  cpkoi8_u,
  koi8_u;

const
  { Independent expected vector transcribed from RFC 2319, bytes $80..$FF. }
  ExpectedHigh: array[0..127] of Cardinal = (
    $2500, $2502, $250C, $2510, $2514, $2518, $251C, $2524,
    $252C, $2534, $253C, $2580, $2584, $2588, $258C, $2590,
    $2591, $2592, $2593, $2320, $25A0, $2219, $221A, $2248,
    $2264, $2265, $00A0, $2321, $00B0, $00B2, $00B7, $00F7,
    $2550, $2551, $2552, $0451, $0454, $2554, $0456, $0457,
    $2557, $2558, $2559, $255A, $255B, $0491, $255D, $255E,
    $255F, $2560, $2561, $0401, $0404, $2563, $0406, $0407,
    $2566, $2567, $2568, $2569, $256A, $0490, $256C, $00A9,
    $044E, $0430, $0431, $0446, $0434, $0435, $0444, $0433,
    $0445, $0438, $0439, $043A, $043B, $043C, $043D, $043E,
    $043F, $044F, $0440, $0441, $0442, $0443, $0436, $0432,
    $044C, $044B, $0437, $0448, $044D, $0449, $0447, $044A,
    $042E, $0410, $0411, $0426, $0414, $0415, $0424, $0413,
    $0425, $0418, $0419, $041A, $041B, $041C, $041D, $041E,
    $041F, $042F, $0420, $0421, $0422, $0423, $0416, $0412,
    $042C, $042B, $0417, $0428, $042D, $0429, $0427, $042A
  );

procedure Fail(const AName, ADetail: ShortString);
begin
  WriteLn('FAIL ', AName, ': ', ADetail);
  Halt(1);
end;

function OneByte(AByte: Byte): RawByteString;
begin
  Result := Chr(AByte);
end;

procedure AppendExpectedUtf8(var ADest: RawByteString;
  ACodePoint: Cardinal);
begin
  if ACodePoint <= $7F then
    ADest := ADest + Chr(Byte(ACodePoint))
  else if ACodePoint <= $7FF then
  begin
    ADest := ADest + Chr(Byte($C0 or (ACodePoint shr 6)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end
  else if ACodePoint <= $FFFF then
  begin
    ADest := ADest + Chr(Byte($E0 or (ACodePoint shr 12)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end
  else
  begin
    ADest := ADest + Chr(Byte($F0 or (ACodePoint shr 18)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 12) and $3F)));
    ADest := ADest + Chr(Byte($80 or ((ACodePoint shr 6) and $3F)));
    ADest := ADest + Chr(Byte($80 or (ACodePoint and $3F)));
  end;
end;

function ExpectedCodePoint(AByte: Byte): Cardinal;
begin
  if AByte < $80 then
    Result := AByte
  else
    Result := ExpectedHigh[AByte - $80];
end;

procedure TestIdentifiers;
begin
  if KOI8_U_ID <> 'koi8-u' then
    Fail('profile ID', 'expected koi8-u');
  if KOI8_U_NAME <> 'KOI8-U' then
    Fail('profile name', 'expected KOI8-U');
  if KOI8_U_CODEPAGE <> 21866 then
    Fail('Windows code page', 'expected CP21866');
  if KOI8_U_MIBENUM <> 2088 then
    Fail('IANA MIBenum', 'expected 2088');
  WriteLn('PASS KOI8-U identifiers: koi8-u / CP21866 / MIBenum 2088');
end;

procedure TestAllMappings;
var
  I, J: SizeInt;
  Actual, Expected: Cardinal;
  EncodedByte: Byte;
  Source, Decoded, Reencoded, ExpectedUtf8: RawByteString;
begin
  for I := 0 to 127 do
  begin
    for J := I + 1 to 127 do
      if ExpectedHigh[I] = ExpectedHigh[J] then
        Fail('RFC vector uniqueness', 'duplicate Unicode scalar in upper half');
  end;

  Source := '';
  for I := 0 to 255 do
  begin
    if I < $80 then
      Expected := Cardinal(I)
    else
      Expected := ExpectedHigh[I - $80];

    if not Koi8UCodePointForByte(Byte(I), Actual) then
      Fail('byte mapping', 'mapping unexpectedly absent');
    if Actual <> Expected then
      Fail('RFC 2319 byte mapping', 'byte-to-scalar mapping mismatch');

    if not Koi8UByteForCodePoint(Expected, EncodedByte) then
      Fail('scalar mapping', 'RFC scalar is not encodable');
    if EncodedByte <> Byte(I) then
      Fail('scalar mapping', 'scalar-to-byte mapping mismatch');

    Source := Source + Chr(Byte(I));
    ExpectedUtf8 := '';
    AppendExpectedUtf8(ExpectedUtf8, Expected);
    if Koi8UDecode(OneByte(Byte(I)), Decoded) <> koi8UOK then
      Fail('single-byte decode', 'valid KOI8-U byte was rejected');
    if Decoded <> ExpectedUtf8 then
      Fail('single-byte decode', 'UTF-8 output differs from RFC vector');
    if Koi8UEncode(Decoded, Reencoded) <> koi8UOK then
      Fail('single-byte encode', 'decoded scalar could not be re-encoded');
    if Reencoded <> OneByte(Byte(I)) then
      Fail('single-byte round-trip', 'byte did not round-trip exactly');
  end;

  if Koi8UDecode(Source, Decoded) <> koi8UOK then
    Fail('256-byte decode', 'full byte stream was rejected');
  if Koi8UEncode(Decoded, Reencoded) <> koi8UOK then
    Fail('256-byte encode', 'decoded stream could not be re-encoded');
  if Reencoded <> Source then
    Fail('256-byte round-trip', 'full byte stream changed');
  WriteLn('PASS RFC 2319 table: 256 exact mappings and full byte round-trip');
end;

procedure TestAsciiIdentity;
var
  I: SizeInt;
  AByte: Byte;
  CodePoint: Cardinal;
begin
  for I := 0 to 127 do
  begin
    AByte := $FF;
    if not Koi8UByteForCodePoint(Cardinal(I), AByte) then
      Fail('ASCII identity', 'ASCII scalar was not encodable');
    if AByte <> Byte(I) then
      Fail('ASCII identity', 'ASCII scalar changed byte value');
    if not Koi8UCodePointForByte(Byte(I), CodePoint) then
      Fail('ASCII identity', 'ASCII byte was not decodable');
    if CodePoint <> Cardinal(I) then
      Fail('ASCII identity', 'ASCII byte changed scalar value');
  end;
  WriteLn('PASS ASCII identity: 128/128');
end;

procedure CheckByteForCodePoint(ACodePoint: Cardinal; AExpected: Byte);
var
  Actual: Byte;
begin
  if not Koi8UByteForCodePoint(ACodePoint, Actual) then
    Fail('RFC Ukrainian control point', 'code point is not encodable');
  if Actual <> AExpected then
    Fail('RFC Ukrainian control point', 'unexpected byte position');
end;

procedure TestRfcControlPoints;
begin
  CheckByteForCodePoint($0451, $A3);
  CheckByteForCodePoint($0454, $A4);
  CheckByteForCodePoint($0456, $A6);
  CheckByteForCodePoint($0457, $A7);
  CheckByteForCodePoint($0491, $AD);
  CheckByteForCodePoint($0401, $B3);
  CheckByteForCodePoint($0404, $B4);
  CheckByteForCodePoint($0406, $B6);
  CheckByteForCodePoint($0407, $B7);
  CheckByteForCodePoint($0490, $BD);
  CheckByteForCodePoint($2500, $80);
  CheckByteForCodePoint($221A, $96);
  CheckByteForCodePoint($00A9, $BF);
  CheckByteForCodePoint($042A, $FF);
  WriteLn('PASS RFC control points: Ukrainian pairs, graphics, math and symbols');
end;

procedure TestFpcRtlAgreement;
var
  Mapping: punicodemap;
  I: SizeInt;
  ActualCodePoint: Cardinal;
  ActualEncoding: string;
begin
  { FPC's upstream RTL registers its own KOI8-U table through cpkoi8_u.
    Compare every forward and reverse mapping against that implementation. }
  Mapping := GetMap(KOI8_U_CODEPAGE);
  if Mapping = nil then
    Fail('FPC RTL KOI8-U registration', 'cpkoi8_u did not register CP21866');
  if Mapping^.cpname <> KOI8_U_ID then
    Fail('FPC RTL KOI8-U name', 'registered charset name differs');
  if Mapping^.cp <> KOI8_U_CODEPAGE then
    Fail('FPC RTL KOI8-U code page', 'registered code page differs');
  if Mapping^.lastchar <> 255 then
    Fail('FPC RTL KOI8-U range', 'expected the full 256-byte table');

  for I := 0 to 255 do
  begin
    ActualCodePoint := GetUnicode(Chr(I), Mapping);
    if ActualCodePoint <> ExpectedCodePoint(Byte(I)) then
      Fail('FPC RTL forward mapping', 'FPC and RFC 2319 differ');
    ActualEncoding := GetAscii(Word(ActualCodePoint), Mapping);
    if Length(ActualEncoding) <> 1 then
      Fail('FPC RTL reverse mapping', 'expected one output byte');
    if Ord(ActualEncoding[1]) <> I then
      Fail('FPC RTL reverse mapping', 'FPC and RFC 2319 differ');
  end;
  WriteLn('PASS upstream FPC RTL cpkoi8_u: 256 forward and reverse mappings');
end;

procedure CheckEncodeError(const AName: ShortString;
  const ASource: RawByteString; AExpected: TKoi8UStatus);
var
  Encoded: RawByteString;
  Status: TKoi8UStatus;
begin
  Encoded := 'must be cleared';
  Status := Koi8UEncode(ASource, Encoded);
  if Status <> AExpected then
    Fail(AName, Koi8UStatusText(Status));
  if Encoded <> '' then
    Fail(AName, 'failure returned a partial output buffer');
end;

procedure TestRejections;
begin
  CheckEncodeError('stray continuation byte', Chr($80), koi8UInvalidUtf8);
  CheckEncodeError('overlong two-byte sequence',
    Chr($C0) + Chr($AF), koi8UInvalidUtf8);
  CheckEncodeError('overlong three-byte sequence',
    Chr($E0) + Chr($80) + Chr($80), koi8UInvalidUtf8);
  CheckEncodeError('UTF-8 surrogate',
    Chr($ED) + Chr($A0) + Chr($80), koi8UInvalidUtf8);
  CheckEncodeError('scalar above U+10FFFF',
    Chr($F4) + Chr($90) + Chr($80) + Chr($80), koi8UInvalidUtf8);
  CheckEncodeError('truncated UTF-8',
    Chr($E2) + Chr($82), koi8UInvalidUtf8);
  CheckEncodeError('invalid leading byte', Chr($F5), koi8UInvalidUtf8);
  CheckEncodeError('unrepresentable BMP scalar',
    Chr($E6) + Chr($BC) + Chr($A2), koi8UUnrepresentable);
  CheckEncodeError('unrepresentable supplementary scalar',
    Chr($F0) + Chr($9F) + Chr($98) + Chr($80), koi8UUnrepresentable);
  WriteLn('PASS strict rejection: malformed UTF-8, surrogates and unrepresentable scalars');
end;

begin
  TestIdentifiers;
  TestFpcRtlAgreement;
  TestAsciiIdentity;
  TestAllMappings;
  TestRfcControlPoints;
  TestRejections;
  WriteLn('PASS KOI8-U self-test');
end.
