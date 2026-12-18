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
  CheckRoundTrip('Ukraine', 'Укра╖на', 'Ykrajina');
  CheckRoundTrip('Kyiv', 'Ки╖в', 'Kujiv');
  CheckRoundTrip('Shchuka', 'Щука', 'Shchyka');
  CheckRoundTrip('Shchastia', 'Щастя', 'Shchastja');
  CheckRoundTrip('School', 'Школа', 'Shkola');
  CheckRoundTrip('Chocolate', 'Шоколад', 'Shokolad');
  CheckRoundTrip('Khata', 'Хата', 'Xata');
  CheckRoundTrip('Vyshnia', 'Вишня', 'Vushnja');
  CheckRoundTrip('HardG', 'гора', 'gora');
  CheckRoundTrip('SoftG', '╜анок', 'gganok');
  CheckRoundTrip('SoftGInWord', '╜удзик', 'ggydzuk');
  CheckRoundTrip('GAndGg', 'грати ╜рати', 'gratu ggratu');

  CheckRoundTrip('J plus O', 'йод район', 'jod rajon');
  CheckRoundTrip('Yotated boundary', 'майя його', 'majja jogo');
  CheckRoundTrip('Yotated vowels', 'Я ╢ ╥ Ю', 'Ja Je Ji Jy');

  CheckRoundTrip('Soft sign', 'м╕льярд', 'mil''jard');
  CheckRoundTrip('Prefix apostrophe', 'п╕д''╖зд', 'pid''jizd');
  CheckRoundTrip('Foreign-word apostrophe', '╕н''╓кц╕я', 'in''jekcija');
  CheckRoundTrip('Prefix apostrophe 2', 'суб''╓кт', 'syb''jekt');
  CheckRoundTrip('Burian', 'бур''ян', 'byr''jan');
  CheckRoundTrip('Upper soft sign', 'С╤ЛЬ', 'SIL''');
  CheckRoundTrip('Upper apostrophe', 'М''ЯТА', 'M''JaTA');

  CheckRoundTrip('Full alphabet lower',
    'а б в г ╜ д е ╓ ж з и ╕ ╖ й к л м н о п р с т у ф х ц ч ш щ ь ю я',
    'a b v g gg d e je zh z u i ji j k l m n o p r s t y f x c ch sh shch ' +
      ''' jy ja');
  CheckRoundTrip('Full alphabet upper',
    'А Б В Г ╫ Д Е ╢ Ж З И ╤ ╥ Й К Л М Н О П Р С Т У Ф Х Ц Ч Ш Щ Ю Я',
    'A B V G Gg D E Je Zh Z U I Ji J K L M N O P R S T Y F X C Ch Sh Shch Jy Ja');

  CheckRoundTrip('Mixed ASCII', 'WSM 2.0', '~57~53~4D 2.0');
  CheckRoundTrip('Mixed foreign Unicode', 'Ки╖в - Kyiv',
    'Kujiv ~E2~80~94 ~4B~79~69~76');
  CheckRoundTrip('Literal tilde', 'тест ~ знак', 'test ~7E znak');
  CheckRoundTrip('Digits punctuation', 'No 42: тест!', '~E2~84~96 42: test!');

  CheckCorpusRoundTrip('Natural Ukrainian prose',
    'Щоранку Мар''яна в╕дчиня╓ в╕кно й дивиться на подв╕р''я. На ╜анку ' +
    'чека╓ к╕т Шоколад, а б╕ля старо╖ вишн╕ дзижчать бджоли. П╕сля дощу ' +
    'стежка блищить, у калюжах в╕дбиваються хмари, ╕ сонце повол╕ ' +
    'з╕гр╕ва╓ землю.' + #10 +
    'У суботу друз╕ ╖дуть до Ки╓ва: вони беруть книжки, зошит, яблука ' +
    'та пляшку води. "Не забудь п╕д''╖зд ╕ ключ╕", - нагаду╓ сестра. ' +
    'На вокзал╕ оголошують: "По╖зд вируша╓ о 18:45; посадка трива╓ ' +
    'ще десять хвилин".' + #10#10 +
    '╫анок старо╖ хати прикрашений р╕зьбленими дошками; господар каже, ' +
    'що щастя - це коли поруч р╕дн╕, ╓ час на розмову й можна спок╕йно ' +
    'працювати над важливою справою. В╕н дода╓: "Знання, уважн╕сть ╕ ' +
    'чесн╕сть допомагають знаходити р╕шення нав╕ть у складних ситуац╕ях".');

  CheckDecode('Soft sign is contextual', 'l''on', 'льон');
  CheckDecode('Shch longest token', 'Shchyka', 'Щука');
  CheckDecode('Gg longest token', 'Gganok', '╫анок');

  CheckEncodeError('Reject malformed UTF-8', #$C0#$AF, latunkaInvalidUtf8);
  CheckDecodeError('Reject non-ASCII Latin bytes', #$D0#$90, latunkaInvalidLatin);
  CheckDecodeError('Reject unknown H token', 'hata', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown Q token', 'qwerty', latunkaInvalidLatin);
  CheckDecodeError('Reject unknown W token', 'wola', latunkaInvalidLatin);
  CheckDecodeError('Reject malformed escape', '~G0', latunkaInvalidEscape);
  CheckDecodeError('Reject truncated escape', '~F', latunkaInvalidEscape);

  WriteLn('All Latunka tests passed.');
end.
