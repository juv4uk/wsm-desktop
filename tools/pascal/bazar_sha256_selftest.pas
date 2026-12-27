{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест bazar_sha256 на стандартних векторах FIPS 180-4.
  Якщо дайджест не збігається з опублікованим - реалізація зламана. }
program bazar_sha256_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_sha256, cwstring, wsm_utf8_locale;

const
  { Порожній рядок. }
  EmptyDigest = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  { "abc". }
  AbcDigest   = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
  { "The quick brown fox jumps over the lazy dog". }
  FoxDigest   = 'd7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592';
  { 64 однакові літери "a". }
  LongA       = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  LongADigest = 'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb';

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function ARepeat(N: Integer): string;
begin
  Result := '';
  while Length(Result) < N do
    Result := Result + 'a';
end;

var
  M: TMemoryStream;
  FromStream, Big: string;
begin
  Failures := 0;

  { 1. Порожній рядок. }
  Check(Sha256String('') = EmptyDigest, 'SHA-256 порожнього рядка');

  { 2. Класичний короткий вектор. }
  Check(Sha256String('abc') = AbcDigest, 'SHA-256 "abc"');

  { 3. Довший рядок, що перетинає межу блоку. }
  Check(Sha256String('The quick brown fox jumps over the lazy dog') = FoxDigest,
        'SHA-256 "quick brown fox"');

  { 4. Рівно один блок із повторів - перевіряє доповнення. }
  Check(Sha256String(LongA) = LongADigest, 'SHA-256 шістдесяти чотирьох "a"');

  { 5. Довжина дайджесту завжди 64 шістнадцяткові символи. }
  Check(Length(Sha256String('')) = 64, 'довжина дайджесту 64');
  Check(Length(Sha256String('будь-що')) = 64, 'довжина дайджесту 64 для довільного');

  { 6. Потоковий і рядковий варіанти дають те саме. }
  M := TMemoryStream.Create;
  try
    M.Position := 0;
    FromStream := Sha256Stream(M);
  finally
    M.Free;
  end;
  Check(FromStream = EmptyDigest, 'порожній потік дає дайджест порожнечі');

  { 7. Межі доповнення (55/56, 63/64/65, 119/120, 127/128 байтів) - і в рядку,
    і в потоці: після переходу на спільне ядро HashFeed шматок може прийти
    будь-якої довжини. Вектори - SHA-256 рядка з n літер "a". }
  Check(Sha256String(ARepeat(55)) =
        '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318', 'SHA-256 55 "a"');
  Check(Sha256String(ARepeat(56)) =
        'b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a', 'SHA-256 56 "a"');
  Check(Sha256String(ARepeat(63)) =
        '7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34', 'SHA-256 63 "a"');
  Check(Sha256String(ARepeat(65)) =
        '635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0', 'SHA-256 65 "a"');
  Check(Sha256String(ARepeat(119)) =
        '31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb', 'SHA-256 119 "a"');
  Check(Sha256String(ARepeat(120)) =
        '2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c', 'SHA-256 120 "a"');
  Check(Sha256String(ARepeat(127)) =
        'c57e9278af78fa3cab38667bef4ce29d783787a2f731d4e12200270f0c32320a', 'SHA-256 127 "a"');
  Check(Sha256String(ARepeat(128)) =
        '6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e', 'SHA-256 128 "a"');

  M := TMemoryStream.Create;
  try
    M.WriteBuffer(PChar(ARepeat(128))^, 128);
    M.Position := 0;
    FromStream := Sha256Stream(M);
  finally
    M.Free;
  end;
  Check(FromStream =
        '6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e', 'потік 128 "a"');

  { 8. Рядок довший за 65535 байтів. У режимі fpc Integer 16-бітний, тож
    лічильник довжини на Integer різав рядок до Length mod 65536 (і #3426
    так зламав огляд пакетів у ui: beta на 5 МБ хешувалася як 19264 байти).
    Вектори — SHA-256 рядка з n літер "a", пораховані незалежно. }
  Big := StringOfChar('a', 65536);
  Check(Sha256String(Big) =
        'bf718b6f653bebc184e1479f1935b8da974d701b893afcf49e701f3e2f9f9c5a', 'SHA-256 65536 "a"');
  Big := StringOfChar('a', 70000);
  Check(Sha256String(Big) =
        '66915c0872933db504e7578828dd85b7e74a4e0a061f9756793b89c4151bd4b5', 'SHA-256 70000 "a"');
  Big := StringOfChar('a', 100000);
  Check(Sha256String(Big) =
        '6d1cf22d7cc09b085dfc25ee1a1f3ae0265804c607bc2074ad253bcc82fd81ee', 'SHA-256 100000 "a"');

  M := TMemoryStream.Create;
  try
    M.WriteBuffer(PChar(Big)^, Length(Big));
    M.Position := 0;
    FromStream := Sha256Stream(M);
  finally
    M.Free;
  end;
  Check(FromStream = Sha256String(Big), 'рядок і потік на 100000 "a" дають те саме');

  WriteLn('bazar_sha256 selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
