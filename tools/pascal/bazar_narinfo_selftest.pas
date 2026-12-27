{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест bazar_narinfo: перекодування SHA-256 у Nix base32.
  Два опубліковані вектори - порожній рядок і "abc" - плюс інваріанти. }
program bazar_narinfo_selftest;

{$mode fpc}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_narinfo, cwstring, wsm_utf8_locale;

const
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  { SHA-256("") у Nix base32. }
  EmptySha256 = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  EmptyNix32  = '0mdqa9w1p6cmli6976v4wi0sw9r4p5prkj7lzfd1877wk11c9c73';
  { SHA-256("abc") у Nix base32. }
  AbcSha256 = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
  AbcNix32  = '1b8m03r63zqhnjf7l5wnldhh7c134ap5vpj0850ymkq1iyzicy5s';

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

function OnlyNixChars(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := Length(S) > 0;
  for I := 1 to Length(S) do
    if Pos(S[I], Nix32Alphabet) = 0 then
      Result := False;
end;

var
  Out32: string;
begin
  Failures := 0;

  { 1. Опубліковані вектори. }
  Check(NarInfoHashNixBase32(EmptySha256) = EmptyNix32, 'SHA-256("") у Nix32');
  Check(NarInfoHashNixBase32(AbcSha256) = AbcNix32, 'SHA-256("abc") у Nix32');

  { 2. Довжина завжди 52 для 256 бітів. }
  Out32 := NarInfoHashNixBase32(EmptySha256);
  Check(Length(Out32) = 52, 'довжина Nix32 - 52 символи');

  { 3. Алфавіт без e, o, u, t. }
  Check(OnlyNixChars(Out32), 'усі символи з алфавіту Nix32');
  Check(Pos('e', Out32) = 0, 'літери e немає');
  Check(Pos('o', Out32) = 0, 'літери o немає');

  { 4. Некоректний вхід дає порожній рядок, а не сміття. }
  Check(NarInfoHashNixBase32('') = '', 'порожній вхід -> порожній результат');
  Check(NarInfoHashNixBase32('abc') = '', 'короткий вхід -> порожній результат');
  Check(NarInfoHashNixBase32(StringOfChar('z', 64)) = '',
        'нешістнадцятковий вхід -> порожній результат');

  { 5. Детермінованість. }
  Check(NarInfoHashNixBase32(AbcSha256) = NarInfoHashNixBase32(AbcSha256),
        'той самий вхід дає той самий результат');

  WriteLn('bazar_narinfo selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
