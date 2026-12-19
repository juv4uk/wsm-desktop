{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program latunka_selftest;

{$mode objfpc}{$H+}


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
  CheckRoundTrip('Ukraine', '�������', 'Ykrajina');
  CheckRoundTrip('Kyiv', '�ɧ�', 'Kujiv');
  CheckRoundTrip('Shchuka', '����', 'Shchyka');
  CheckRoundTrip('Shchastia', '�����', 'Shchastja');
  CheckRoundTrip('School', '�����', 'Shkola');
  CheckRoundTrip('Chocolate', '�������', 'Shokolad');
  CheckRoundTrip('Khata', '����', 'Xata');
  CheckRoundTrip('Vyshnia', '�����', 'Vushnja');
  CheckRoundTrip('HardG', '����', 'gora');
  CheckRoundTrip('SoftG', '�����', 'gganok');
  CheckRoundTrip('SoftGInWord', '������', 'ggydzuk');
  CheckRoundTrip('GAndGg', '����� �����', 'gratu ggratu');

  CheckRoundTrip('J plus O', '��� �����', 'jod rajon');
  CheckRoundTrip('Yotated boundary', '���� ����', 'majja jogo');
  CheckRoundTrip('Yotated vowels', '� � � �', 'Ja Je Ji Jy');

  CheckRoundTrip('Soft sign', 'ͦ�����', 'mil''jard');
  CheckRoundTrip('Prefix apostrophe', 'Ц�''���', 'pid''jizd');
  CheckRoundTrip('Foreign-word apostrophe', '��''��æ�', 'in''jekcija');
  CheckRoundTrip('Prefix apostrophe 2', '���''���', 'syb''jekt');
  CheckRoundTrip('Burian', '���''��', 'byr''jan');
  CheckRoundTrip('Upper soft sign', '���', 'SIL''');
  CheckRoundTrip('Upper apostrophe', '�''���', 'M''JaTA');

  CheckRoundTrip('Full alphabet lower',
    '� � � � � � � � � � � � � � � � � � � � � � � � � � � � � � � � �',
    'a b v g gg d e je zh z u i ji j k l m n o p r s t y f x c ch sh shch ' +
      ''' jy ja');
  CheckRoundTrip('Full alphabet upper',
    '� � � � � � � � � � � � � � � � � � � � � � � � � � � � � � � �',
    'A B V G Gg D E Je Zh Z U I Ji J K L M N O P R S T Y F X C Ch Sh Shch Jy Ja');

  CheckRoundTrip('Mixed ASCII', 'WSM 2.0', '~57~53~4D 2.0');
  CheckRoundTrip('Mixed foreign Unicode', '�ɧ� - Kyiv',
    'Kujiv ~E2~80~94 ~4B~79~69~76');
  CheckRoundTrip('Literal tilde', '���� ~ ����', 'test ~7E znak');
  CheckRoundTrip('Digits punctuation', 'N 42: ����!', '~E2~84~96 42: test!');

  CheckCorpusRoundTrip('Natural Ukrainian prose',
    '������� ���''��� צ����Ѥ צ��� � �������� �� ���צ�''�. �� ����� ' +
    '����� ˦� �������, � ¦�� ����ϧ ���Φ �������� ������. ���� ���� ' +
    '������ �������, � ������� צ���������� �����, � ����� ����̦ ' +
    'ڦ�Ҧ��� �����.' + #10 +
    '� ������ ���ڦ ����� �� �ɤ��: ���� ������ ������, �����, ������ ' +
    '�� ������ ����. ~�� ������ Ц�''��� � ���ަ~, - �����դ ������. ' +
    '�� �����̦ ����������: ~�ϧ�� ������� � 18:45; ������� ������ ' +
    '�� ������ ������~.' + #10#10 +
    '����� ����ϧ ���� ����������� Ҧ��������� �������; �������� ����, ' +
    '�� ����� - �� ���� ����� Ҧ�Φ, � ��� �� ������� � ����� ���˦��� ' +
    '��������� ��� �������� �������. ��� �����: ~������, ����Φ��� � ' +
    '���Φ��� ����������� ��������� Ҧ����� ��צ�� � �������� �����æ��~.');

  CheckDecode('Soft sign is contextual', 'l''on', '����');
  CheckDecode('Shch longest token', 'Shchyka', '����');
  CheckDecode('Gg longest token', 'Gganok', '�����');

  CheckEncodeError('Reject malformed UTF-8', #$C0#$AF, latunkaInvalidUtf8);
  CheckDecodeError('Reject non-ASCII Latin bytes', #$D0#$90, latunkaInvalidLatin);
  CheckDecodeError('Reject unknown H token', 'hata', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown Q token', 'qwerty', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown W token', 'wola', latunkaInvalidLatin);
  CheckDecodeError('Reject malformed escape', '~G0', latunkaInvalidEscape);
  CheckDecodeError('Reject truncated escape', '~F', latunkaInvalidEscape);

  WriteLn('All Latunka tests passed.');
end.
