{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program latunka_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  latunka;

procedure Fail(const Name, Detail: ShortString);
begin
  WriteLn('FAIL ', Name, ': ', Detail);
  Halt(1);
end;

procedure CheckRoundTrip(const Name: ShortString;
  const Source, ExpectedLatin: RawByteString);
var
  Encoded, Decoded: RawByteString;
  Status: TLatunkaStatus;
  I: SizeInt;
begin
  Status := LatunkaEncode(Source, Encoded);
  if Status <> latunkaOK then
    Fail(Name, LatunkaStatusText(Status));
  if Encoded <> ExpectedLatin then
  begin
    WriteLn('  expected: ', ExpectedLatin);
    WriteLn('  actual:   ', Encoded);
    Fail(Name, 'unexpected encoding');
  end;
  for I := 1 to Length(Encoded) do
    if Ord(Encoded[I]) > $7F then
      Fail(Name, 'encoder produced non-ASCII output');

  Status := LatunkaDecode(Encoded, Decoded);
  if Status <> latunkaOK then
    Fail(Name, LatunkaStatusText(Status));
  if Decoded <> Source then
  begin
    WriteLn('  source:  ', Source);
    WriteLn('  encoded: ', Encoded);
    WriteLn('  decoded: ', Decoded);
    Fail(Name, 'round-trip mismatch');
  end;
  WriteLn('PASS ', Name, ' -> ', Encoded);
end;

procedure CheckCorpusRoundTrip(const Name: ShortString;
  const Source: RawByteString);
var
  Encoded, Decoded, Reencoded: RawByteString;
  Status: TLatunkaStatus;
  I: SizeInt;
begin
  Status := LatunkaEncode(Source, Encoded);
  if Status <> latunkaOK then
    Fail(Name, 'encode: ' + LatunkaStatusText(Status));

  for I := 1 to Length(Encoded) do
    if Ord(Encoded[I]) > $7F then
      Fail(Name, 'encoder produced non-ASCII output');

  Status := LatunkaDecode(Encoded, Decoded);
  if Status <> latunkaOK then
    Fail(Name, 'decode: ' + LatunkaStatusText(Status));
  if Decoded <> Source then
  begin
    WriteLn('  source bytes:  ', Length(Source));
    WriteLn('  decoded bytes: ', Length(Decoded));
    Fail(Name, 'decoded text differs from source');
  end;

  Status := LatunkaEncode(Decoded, Reencoded);
  if Status <> latunkaOK then
    Fail(Name, 're-encode: ' + LatunkaStatusText(Status));
  if Reencoded <> Encoded then
    Fail(Name, 'Latin output is not canonical after decode/encode');

  WriteLn('PASS ', Name, ': source=', Length(Source),
    ' bytes; ASCII=', Length(Encoded), ' bytes; exact round-trip');
end;

procedure CheckDecode(const Name: ShortString;
  const Source, Expected: RawByteString);
var
  Decoded: RawByteString;
  Status: TLatunkaStatus;
begin
  Status := LatunkaDecode(Source, Decoded);
  if Status <> latunkaOK then
    Fail(Name, LatunkaStatusText(Status));
  if Decoded <> Expected then
  begin
    WriteLn('  input:    ', Source);
    WriteLn('  expected: ', Expected);
    WriteLn('  actual:   ', Decoded);
    Fail(Name, 'unexpected decoded text');
  end;
  WriteLn('PASS ', Name);
end;

procedure CheckEncodeError(const Name: ShortString;
  const Source: RawByteString; Expected: TLatunkaStatus);
var
  Encoded: RawByteString;
  Status: TLatunkaStatus;
begin
  Status := LatunkaEncode(Source, Encoded);
  if Status <> Expected then
    Fail(Name, 'wrong encoder error status');
  if Encoded <> '' then
    Fail(Name, 'partial output leaked on error');
  WriteLn('PASS ', Name);
end;

procedure CheckDecodeError(const Name: ShortString;
  const Source: RawByteString; Expected: TLatunkaStatus);
var
  Decoded: RawByteString;
  Status: TLatunkaStatus;
begin
  Status := LatunkaDecode(Source, Decoded);
  if Status <> Expected then
    Fail(Name, 'wrong decoder error status');
  if Decoded <> '' then
    Fail(Name, 'partial output leaked on error');
  WriteLn('PASS ', Name);
end;

begin
  CheckRoundTrip('Ukraine', #$F5#$CB#$D2#$C1#$A7#$CE#$C1'', 'Ykrajina');
  CheckRoundTrip('Kyiv', #$EB#$C9#$A7#$D7'', 'Kujiv');
  CheckRoundTrip('Shchuka', #$FD#$D5#$CB#$C1'', 'Shchyka');
  CheckRoundTrip('Shchastia', #$FD#$C1#$D3#$D4#$D1'', 'Shchastja');
  CheckRoundTrip('School', #$FB#$CB#$CF#$CC#$C1'', 'Shkola');
  CheckRoundTrip('Chocolate', #$FB#$CF#$CB#$CF#$CC#$C1#$C4'', 'Shokolad');
  CheckRoundTrip('Khata', #$E8#$C1#$D4#$C1'', 'Xata');
  CheckRoundTrip('Vyshnia', #$F7#$C9#$DB#$CE#$D1'', 'Vushnja');
  CheckRoundTrip('HardG', #$C7#$CF#$D2#$C1'', 'gora');
  CheckRoundTrip('SoftG', #$AD#$C1#$CE#$CF#$CB'', 'gganok');
  CheckRoundTrip('SoftGInWord', #$AD#$D5#$C4#$DA#$C9#$CB'', 'ggydzuk');
  CheckRoundTrip('GAndGg', #$C7#$D2#$C1#$D4#$C9' '#$AD#$D2#$C1#$D4#$C9'', 'gratu ggratu');

  CheckRoundTrip('J plus O', #$CA#$CF#$C4' '#$D2#$C1#$CA#$CF#$CE'', 'jod rajon');
  CheckRoundTrip('Yotated boundary', #$CD#$C1#$CA#$D1' '#$CA#$CF#$C7#$CF'', 'majja jogo');
  CheckRoundTrip('Yotated vowels', #$F1' '#$B4' '#$B7' '#$E0'', 'Ja Je Ji Jy');

  CheckRoundTrip('Soft sign', #$CD#$A6#$CC#$D8#$D1#$D2#$C4'', 'mil''jard');
  CheckRoundTrip('Prefix apostrophe', #$D0#$A6#$C4''''#$A7#$DA#$C4'', 'pid''jizd');
  CheckRoundTrip('Foreign-word apostrophe', #$A6#$CE''''#$A4#$CB#$C3#$A6#$D1'', 'in''jekcija');
  CheckRoundTrip('Prefix apostrophe 2', #$D3#$D5#$C2''''#$A4#$CB#$D4'', 'syb''jekt');
  CheckRoundTrip('Burian', #$C2#$D5#$D2''''#$D1#$CE'', 'byr''jan');
  CheckRoundTrip('Upper soft sign', #$F3#$B6#$EC#$F8'', 'SIL''');
  CheckRoundTrip('Upper apostrophe', #$ED''''#$F1#$F4#$E1'', 'M''JaTA');

  CheckRoundTrip('Full alphabet lower',
    #$C1' '#$C2' '#$D7' '#$C7' '#$AD' '#$C4' '#$C5' '#$A4' '#$D6' '#$DA' '#$C9' '#$A6' '#$A7' '#$CA' '#$CB' '#$CC' '#$CD' '#$CE' '#$CF' '#$D0' '#$D2' '#$D3' '#$D4' '#$D5' '#$C6' '#$C8' '#$C3' '#$DE' '#$DB' '#$DD' '#$D8' '#$C0' '#$D1'',
    'a b v g gg d e je zh z u i ji j k l m n o p r s t y f x c ch sh shch ' +
      ''' jy ja');
  CheckRoundTrip('Full alphabet upper',
    #$E1' '#$E2' '#$F7' '#$E7' '#$BD' '#$E4' '#$E5' '#$B4' '#$F6' '#$FA' '#$E9' '#$B6' '#$B7' '#$EA' '#$EB' '#$EC' '#$ED' '#$EE' '#$EF' '#$F0' '#$F2' '#$F3' '#$F4' '#$F5' '#$E6' '#$E8' '#$E3' '#$FE' '#$FB' '#$FD' '#$E0' '#$F1'',
    'A B V G Gg D E Je Zh Z U I Ji J K L M N O P R S T Y F X C Ch Sh Shch Jy Ja');

  CheckRoundTrip('Mixed ASCII', 'WSM 2.0', '~57~53~4D 2.0');
  CheckRoundTrip('Mixed foreign Unicode', #$EB#$C9#$A7#$D7' - Kyiv',
    'Kujiv ~E2~80~94 ~4B~79~69~76');
  CheckRoundTrip('Literal tilde', #$D4#$C5#$D3#$D4' ~ '#$DA#$CE#$C1#$CB'', 'test ~7E znak');
  CheckRoundTrip('Digits punctuation', 'N 42: '#$D4#$C5#$D3#$D4'!', '~E2~84~96 42: test!');

  CheckCorpusRoundTrip('Natural Ukrainian prose',
    #$FD#$CF#$D2#$C1#$CE#$CB#$D5' '#$ED#$C1#$D2''''#$D1#$CE#$C1' '#$D7#$A6#$C4#$DE#$C9#$CE#$D1#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$CA' '#$C4#$C9#$D7#$C9#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$D0#$CF#$C4#$D7#$A6#$D2''''#$D1'. '#$EE#$C1' '#$AD#$C1#$CE#$CB#$D5' ' +
    #$DE#$C5#$CB#$C1#$A4' '#$CB#$A6#$D4' '#$FB#$CF#$CB#$CF#$CC#$C1#$C4', '#$C1' '#$C2#$A6#$CC#$D1' '#$D3#$D4#$C1#$D2#$CF#$A7' '#$D7#$C9#$DB#$CE#$A6' '#$C4#$DA#$C9#$D6#$DE#$C1#$D4#$D8' '#$C2#$C4#$D6#$CF#$CC#$C9'. '#$F0#$A6#$D3#$CC#$D1' '#$C4#$CF#$DD#$D5' ' +
    #$D3#$D4#$C5#$D6#$CB#$C1' '#$C2#$CC#$C9#$DD#$C9#$D4#$D8', '#$D5' '#$CB#$C1#$CC#$C0#$D6#$C1#$C8' '#$D7#$A6#$C4#$C2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1' '#$C8#$CD#$C1#$D2#$C9', '#$A6' '#$D3#$CF#$CE#$C3#$C5' '#$D0#$CF#$D7#$CF#$CC#$A6' ' +
    #$DA#$A6#$C7#$D2#$A6#$D7#$C1#$A4' '#$DA#$C5#$CD#$CC#$C0'.' + #10 +
    #$F5' '#$D3#$D5#$C2#$CF#$D4#$D5' '#$C4#$D2#$D5#$DA#$A6' '#$A7#$C4#$D5#$D4#$D8' '#$C4#$CF' '#$EB#$C9#$A4#$D7#$C1': '#$D7#$CF#$CE#$C9' '#$C2#$C5#$D2#$D5#$D4#$D8' '#$CB#$CE#$C9#$D6#$CB#$C9', '#$DA#$CF#$DB#$C9#$D4', '#$D1#$C2#$CC#$D5#$CB#$C1' ' +
    #$D4#$C1' '#$D0#$CC#$D1#$DB#$CB#$D5' '#$D7#$CF#$C4#$C9'. "'#$EE#$C5' '#$DA#$C1#$C2#$D5#$C4#$D8' '#$D0#$A6#$C4''''#$A7#$DA#$C4' '#$A6' '#$CB#$CC#$C0#$DE#$A6'", - '#$CE#$C1#$C7#$C1#$C4#$D5#$A4' '#$D3#$C5#$D3#$D4#$D2#$C1'. ' +
    #$EE#$C1' '#$D7#$CF#$CB#$DA#$C1#$CC#$A6' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$C0#$D4#$D8': "'#$F0#$CF#$A7#$DA#$C4' '#$D7#$C9#$D2#$D5#$DB#$C1#$A4' '#$CF' 18:45; '#$D0#$CF#$D3#$C1#$C4#$CB#$C1' '#$D4#$D2#$C9#$D7#$C1#$A4' ' +
    #$DD#$C5' '#$C4#$C5#$D3#$D1#$D4#$D8' '#$C8#$D7#$C9#$CC#$C9#$CE'".' + #10#10 +
    #$BD#$C1#$CE#$CF#$CB' '#$D3#$D4#$C1#$D2#$CF#$A7' '#$C8#$C1#$D4#$C9' '#$D0#$D2#$C9#$CB#$D2#$C1#$DB#$C5#$CE#$C9#$CA' '#$D2#$A6#$DA#$D8#$C2#$CC#$C5#$CE#$C9#$CD#$C9' '#$C4#$CF#$DB#$CB#$C1#$CD#$C9'; '#$C7#$CF#$D3#$D0#$CF#$C4#$C1#$D2' '#$CB#$C1#$D6#$C5', ' +
    #$DD#$CF' '#$DD#$C1#$D3#$D4#$D1' - '#$C3#$C5' '#$CB#$CF#$CC#$C9' '#$D0#$CF#$D2#$D5#$DE' '#$D2#$A6#$C4#$CE#$A6', '#$A4' '#$DE#$C1#$D3' '#$CE#$C1' '#$D2#$CF#$DA#$CD#$CF#$D7#$D5' '#$CA' '#$CD#$CF#$D6#$CE#$C1' '#$D3#$D0#$CF#$CB#$A6#$CA#$CE#$CF' ' +
    #$D0#$D2#$C1#$C3#$C0#$D7#$C1#$D4#$C9' '#$CE#$C1#$C4' '#$D7#$C1#$D6#$CC#$C9#$D7#$CF#$C0' '#$D3#$D0#$D2#$C1#$D7#$CF#$C0'. '#$F7#$A6#$CE' '#$C4#$CF#$C4#$C1#$A4': "'#$FA#$CE#$C1#$CE#$CE#$D1', '#$D5#$D7#$C1#$D6#$CE#$A6#$D3#$D4#$D8' '#$A6' ' +
    #$DE#$C5#$D3#$CE#$A6#$D3#$D4#$D8' '#$C4#$CF#$D0#$CF#$CD#$C1#$C7#$C1#$C0#$D4#$D8' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$C9' '#$D2#$A6#$DB#$C5#$CE#$CE#$D1' '#$CE#$C1#$D7#$A6#$D4#$D8' '#$D5' '#$D3#$CB#$CC#$C1#$C4#$CE#$C9#$C8' '#$D3#$C9#$D4#$D5#$C1#$C3#$A6#$D1#$C8'".');

  CheckDecode('Soft sign is contextual', 'l''on', #$CC#$D8#$CF#$CE'');
  CheckDecode('Shch longest token', 'Shchyka', #$FD#$D5#$CB#$C1'');
  CheckDecode('Gg longest token', 'Gganok', #$BD#$C1#$CE#$CF#$CB'');

  CheckEncodeError('Reject malformed UTF-8', #$C0#$AF, latunkaInvalidUtf8);
  CheckDecodeError('Reject non-ASCII Latin bytes', #$D0#$90, latunkaInvalidLatin);
  CheckDecodeError('Reject unknown H token', 'hata', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown Q token', 'qwerty', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown W token', 'wola', latunkaInvalidLatin);
  CheckDecodeError('Reject malformed escape', '~G0', latunkaInvalidEscape);
  CheckDecodeError('Reject truncated escape', '~F', latunkaInvalidEscape);

  WriteLn('All Latunka tests passed.');
end.
