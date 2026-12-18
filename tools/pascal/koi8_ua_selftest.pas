{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8_ua_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  koi8_ua;

procedure Fail(const AName, ADetail: ShortString);
begin
  WriteLn('FAIL ', AName, ': ', ADetail);
  Halt(1);
end;

function Bytes(const AValues: array of Byte): RawByteString;
var
  I: SizeInt;
begin
  Result := '';
  for I := Low(AValues) to High(AValues) do
    Result := Result + Chr(AValues[I]);
end;

procedure CheckRoundTrip(const AName: ShortString;
  const ASource, AExpectedBytes: RawByteString);
var
  Encoded, Decoded: RawByteString;
  Status: TKoi8UAStatus;
begin
  Status := Koi8UAEncode(ASource, Encoded);
  if Status <> koi8UAOK then
    Fail(AName, Koi8UAStatusText(Status));
  if Encoded <> AExpectedBytes then
    Fail(AName, 'encoded byte sequence differs from the specification');

  Status := Koi8UADecode(Encoded, Decoded);
  if Status <> koi8UAOK then
    Fail(AName, Koi8UAStatusText(Status));
  if Decoded <> ASource then
    Fail(AName, 'UTF-8 round-trip mismatch');
  WriteLn('PASS ', AName);
end;

procedure CheckEncodeError(const AName: ShortString;
  const ASource: RawByteString; AExpected: TKoi8UAStatus);
var
  Encoded: RawByteString;
  Status: TKoi8UAStatus;
begin
  Status := Koi8UAEncode(ASource, Encoded);
  if Status <> AExpected then
    Fail(AName, 'unexpected encoder status: ' + Koi8UAStatusText(Status));
  if Encoded <> '' then
    Fail(AName, 'partial encoder output escaped after failure');
  WriteLn('PASS ', AName);
end;

procedure CheckDecodeError(const AName: ShortString;
  const ASource: RawByteString; AExpected: TKoi8UAStatus);
var
  Decoded: RawByteString;
  Status: TKoi8UAStatus;
begin
  Status := Koi8UADecode(ASource, Decoded);
  if Status <> AExpected then
    Fail(AName, 'unexpected decoder status: ' + Koi8UAStatusText(Status));
  if Decoded <> '' then
    Fail(AName, 'partial decoder output escaped after failure');
  WriteLn('PASS ', AName);
end;

procedure TestAsciiIdentity;
var
  Source, Encoded, Decoded: RawByteString;
  I: SizeInt;
  Status: TKoi8UAStatus;
begin
  SetLength(Source, 128);
  for I := 0 to 127 do
    Source[I + 1] := Chr(Byte(I));

  Status := Koi8UAEncode(Source, Encoded);
  if Status <> koi8UAOK then
    Fail('ASCII encode', Koi8UAStatusText(Status));
  if Encoded <> Source then
    Fail('ASCII encode', '00..7F are not byte-identical');

  Status := Koi8UADecode(Source, Decoded);
  if Status <> koi8UAOK then
    Fail('ASCII decode', Koi8UAStatusText(Status));
  if Decoded <> Source then
    Fail('ASCII decode', '00..7F are not byte-identical');
  WriteLn('PASS ASCII identity: all 128 values');
end;

procedure TestUpperHalfExhaustive;
var
  I: SizeInt;
  Source, Decoded, Reencoded: RawByteString;
  CodePoint: Cardinal;
  ByteValue: Byte;
  Status: TKoi8UAStatus;
  AssignedCount: SizeInt;
begin
  AssignedCount := 0;
  for I := 128 to 255 do
  begin
    Source := Chr(Byte(I));
    if Koi8UACodePointForByte(Byte(I), CodePoint) then
    begin
      Inc(AssignedCount);
      Status := Koi8UADecode(Source, Decoded);
      if Status <> koi8UAOK then
        Fail('upper-half decode', 'assigned byte was rejected');
      Status := Koi8UAEncode(Decoded, Reencoded);
      if Status <> koi8UAOK then
        Fail('upper-half encode', 'decoded letter could not be encoded');
      if Reencoded <> Source then
        Fail('upper-half round-trip', 'letter byte changed');

      if not Koi8UAByteForCodePoint(CodePoint, ByteValue) then
        Fail('reverse lookup', 'decoded code point has no byte mapping');
      if ByteValue <> Byte(I) then
        Fail('reverse lookup', 'byte lookup returned a different position');
    end
    else
    begin
      Status := Koi8UADecode(Source, Decoded);
      if Status <> koi8UAUnassignedByte then
        Fail('reserved upper byte', 'unassigned byte was not rejected');
      if Decoded <> '' then
        Fail('reserved upper byte', 'partial output escaped after failure');
    end;
  end;

  if AssignedCount <> KOI8_UA_LETTER_COUNT then
    Fail('upper-half count', 'expected exactly 66 assigned letter bytes');
  WriteLn('PASS upper half: 66 Ukrainian letters, 62 unassigned bytes');
end;

procedure TestAlphabet;
const
  LowerAlphabet: RawByteString =
    'абвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
  UpperAlphabet: RawByteString =
    'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ';
var
  LowerBytes, UpperBytes: RawByteString;
begin
  LowerBytes := Bytes([
    $C1,$C2,$D7,$C7,$AD,$C4,$C5,$A4,$D6,$DA,$C9,
    $A6,$A7,$CA,$CB,$CC,$CD,$CE,$CF,$D0,$D2,$D3,
    $D4,$D5,$C6,$C8,$C3,$DE,$DB,$DD,$D8,$C0,$D1
  ]);
  UpperBytes := Bytes([
    $E1,$E2,$F7,$E7,$BD,$E4,$E5,$B4,$F6,$FA,$E9,
    $B6,$B7,$EA,$EB,$EC,$ED,$EE,$EF,$F0,$F2,$F3,
    $F4,$F5,$E6,$E8,$E3,$FE,$FB,$FD,$F8,$E0,$F1
  ]);

  if Length(LowerBytes) <> 33 then
    Fail('alphabet fixture', 'lowercase byte table must have 33 entries');
  if Length(UpperBytes) <> 33 then
    Fail('alphabet fixture', 'uppercase byte table must have 33 entries');

  CheckRoundTrip('complete lowercase Ukrainian alphabet',
    LowerAlphabet, LowerBytes);
  CheckRoundTrip('complete uppercase Ukrainian alphabet',
    UpperAlphabet, UpperBytes);
end;

procedure TestSevenBitProjection;
const
  LowerProjection: RawByteString = 'ABWG-DE$VZI&''JKLMNOPRSTUFHC^[]X@Q';
  UpperProjection: RawByteString = 'abwg=de4vzi67jklmnoprstufhc~{}x`q';
  LowerBytes: RawByteString = #$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA +
    #$C9#$A6#$A7#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2#$D3#$D4#$D5#$C6 +
    #$C8#$C3#$DE#$DB#$DD#$D8#$C0#$D1;
  UpperBytes: RawByteString = #$E1#$E2#$F7#$E7#$BD#$E4#$E5#$B4#$F6#$FA +
    #$E9#$B6#$B7#$EA#$EB#$EC#$ED#$EE#$EF#$F0#$F2#$F3#$F4#$F5#$E6 +
    #$E8#$E3#$FE#$FB#$FD#$F8#$E0#$F1;
var
  Projected, Combined: RawByteString;
  I, J: SizeInt;
  Status: TKoi8UAStatus;
begin
  Status := Koi8UAProject7(LowerBytes, Projected);
  if Status <> koi8UAOK then
    Fail('lowercase 7-bit shadow', Koi8UAStatusText(Status));
  if Projected <> LowerProjection then
    Fail('lowercase 7-bit shadow', 'projection differs from the specification');

  Status := Koi8UAProject7(UpperBytes, Projected);
  if Status <> koi8UAOK then
    Fail('uppercase 7-bit shadow', Koi8UAStatusText(Status));
  if Projected <> UpperProjection then
    Fail('uppercase 7-bit shadow', 'projection differs from the specification');

  Combined := LowerBytes + UpperBytes;
  Status := Koi8UAProject7(Combined, Projected);
  if Status <> koi8UAOK then
    Fail('complete 7-bit shadow', Koi8UAStatusText(Status));
  if Length(Projected) <> 66 then
    Fail('complete 7-bit shadow', 'projection is not one ASCII byte per letter');

  for I := 1 to Length(Projected) do
  begin
    if (Ord(Projected[I]) < $20) or (Ord(Projected[I]) > $7E) then
      Fail('7-bit printable range', 'projection contains a non-printable byte');
    for J := I + 1 to Length(Projected) do
      if Projected[I] = Projected[J] then
        Fail('7-bit projection uniqueness', 'two letters share a projection');
  end;

  Status := Koi8UAProject7('WSM 2.0', Projected);
  if (Status <> koi8UAOK) or (Projected <> 'WSM 2.0') then
    Fail('ASCII projection passthrough', 'ASCII text changed');
  WriteLn('PASS explicit KOI 7-bit shadow: 66 distinct printable ASCII values');
end;

procedure TestRejections;
begin
  CheckEncodeError('Russian-only letters rejected',
    'ЁЪЫЭ', koi8UAUnrepresentable);
  CheckEncodeError('Belarusian and extended letters rejected',
    'ўÔ', koi8UAUnrepresentable);
  CheckEncodeError('unrelated Unicode rejected',
    '漢', koi8UAUnrepresentable);
  CheckEncodeError('overlong UTF-8 rejected',
    Chr($C0) + Chr($AF), koi8UAInvalidUtf8);
  CheckEncodeError('truncated UTF-8 rejected',
    Chr($D0), koi8UAInvalidUtf8);

  CheckDecodeError('unassigned graphic slot rejected',
    Chr($A5), koi8UAUnassignedByte);
  CheckDecodeError('removed Russian lowercase slot rejected',
    Chr($D9), koi8UAUnassignedByte);
  CheckDecodeError('removed Russian uppercase slot rejected',
    Chr($F9), koi8UAUnassignedByte);
  CheckDecodeError('ASCII plus unassigned byte is atomic',
    'A' + Chr($A5), koi8UAUnassignedByte);
end;

procedure TestProjectionRejectsReserved;
var
  Projected: RawByteString;
  Status: TKoi8UAStatus;
begin
  Status := Koi8UAProject7('A' + Chr($A5), Projected);
  if Status <> koi8UAUnassignedByte then
    Fail('reserved projection rejection', Koi8UAStatusText(Status));
  if Projected <> '' then
    Fail('reserved projection rejection', 'partial output escaped after failure');
  WriteLn('PASS unassigned bytes cannot enter the 7-bit projection');
end;

begin
  TestAsciiIdentity;
  TestUpperHalfExhaustive;
  TestAlphabet;
  TestSevenBitProjection;
  TestRejections;
  TestProjectionRejectsReserved;
  WriteLn('PASS KOI8-UA self-test');
end.
