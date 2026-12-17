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
  CheckRoundTrip('Ukraine', 'Україна', 'Ykrajina');
  CheckRoundTrip('Kyiv', 'Київ', 'Kujiv');
  CheckRoundTrip('Shchuka', 'Щука', 'Shchyka');
  CheckRoundTrip('Shchastia', 'Щастя', 'Shchastja');
  CheckRoundTrip('School', 'Школа', 'Shkola');
  CheckRoundTrip('Chocolate', 'Шоколад', 'Shokolad');
  CheckRoundTrip('Khata', 'Хата', 'Xata');
  CheckRoundTrip('Vyshnia', 'Вишня', 'Vushnja');
  CheckRoundTrip('HardG', 'гора', 'gora');
  CheckRoundTrip('SoftG', 'ґанок', 'gganok');
  CheckRoundTrip('SoftGInWord', 'ґудзик', 'ggydzuk');
  CheckRoundTrip('GAndGg', 'грати ґрати', 'graty ggraty');

  CheckRoundTrip('J plus O', 'йод район', 'jod rajon');
  CheckRoundTrip('Yotated boundary', 'майя його', 'majja jogo');
  CheckRoundTrip('Yotated vowels', 'Я Є Ї Ю', 'Ja Je Ji Jy');

  CheckRoundTrip('Soft sign', 'мільярд', 'mil''jard');
  CheckRoundTrip('Prefix apostrophe', 'під''їзд', 'pid''jizd');
  CheckRoundTrip('Foreign-word apostrophe', 'ін''єкція', 'in''jekcija');
  CheckRoundTrip('Prefix apostrophe 2', 'суб''єкт', 'syb''jekt');
  CheckRoundTrip('Burian', 'бур''ян', 'byr''jan');
  CheckRoundTrip('Upper soft sign', 'СІЛЬ', 'SIL''');
  CheckRoundTrip('Upper apostrophe', 'М''ЯТА', 'M''JaTA');

  CheckRoundTrip('Full alphabet lower',
    'а б в г ґ д е є ж з и і ї й к л м н о п р с т у ф х ц ч ш щ ь ю я',
    'a b v g gg d e je zh z u i ji j k l m n o p r s t y f x c ch sh shch ' +
      ''' jy ja');
  CheckRoundTrip('Full alphabet upper',
    'А Б В Г Ґ Д Е Є Ж З И І Ї Й К Л М Н О П Р С Т У Ф Х Ц Ч Ш Щ Ю Я',
    'A B V G Gg D E Je Zh Z U I Ji J K L M N O P R S T Y F X C Ch Sh Shch Jy Ja');

  CheckRoundTrip('Mixed ASCII', 'WSM 2.0', '~57~53~4D 2.0');
  CheckRoundTrip('Mixed foreign Unicode', 'Київ — Kyiv',
    'Kujiv ~E2~80~94 ~4B~79~69~76');
  CheckRoundTrip('Literal tilde', 'тест ~ знак', 'test ~7E znak');
  CheckRoundTrip('Digits punctuation', '№ 42: тест!', '~E2~84~96 42: test!');

  CheckDecode('Soft sign is contextual', 'l''on', 'льon');
  CheckDecode('Shch longest token', 'Shchyka', 'Щука');
  CheckDecode('Gg longest token', 'Gganok', 'Ґанок');

  CheckEncodeError('Reject malformed UTF-8', #$C0#$AF, latunkaInvalidUtf8);
  CheckDecodeError('Reject non-ASCII Latin bytes', #$D0#$90, latunkaInvalidLatin);
  CheckDecodeError('Reject unknown H token', 'hata', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown Q token', 'qwerty', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown W token', 'wola', latunkaInvalidLatin);
  CheckDecodeError('Reject malformed escape', '~G0', latunkaInvalidEscape);
  CheckDecodeError('Reject truncated escape', '~F', latunkaInvalidEscape);

  WriteLn('All Latunka tests passed.');
end.
