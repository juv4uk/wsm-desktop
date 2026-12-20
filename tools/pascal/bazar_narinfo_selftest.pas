{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_narinfo: перекодування SHA-256 у Nix base32.
  Два опубл╕кован╕ вектори - порожн╕й рядок ╕ "abc" - плюс ╕нвар╕анти. }
program bazar_narinfo_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, bazar_narinfo;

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

  { 1. Опубл╕кован╕ вектори. }
  Check(NarInfoHashNixBase32(EmptySha256) = EmptyNix32, 'SHA-256("") у Nix32');
  Check(NarInfoHashNixBase32(AbcSha256) = AbcNix32, 'SHA-256("abc") у Nix32');

  { 2. Довжина завжди 52 для 256 б╕т╕в. }
  Out32 := NarInfoHashNixBase32(EmptySha256);
  Check(Length(Out32) = 52, 'довжина Nix32 - 52 символи');

  { 3. Алфав╕т без e, o, u, t. }
  Check(OnlyNixChars(Out32), 'ус╕ символи з алфав╕ту Nix32');
  Check(Pos('e', Out32) = 0, 'л╕тери e нема╓');
  Check(Pos('o', Out32) = 0, 'л╕тери o нема╓');

  { 4. Некоректний вх╕д да╓ порожн╕й рядок, а не см╕ття. }
  Check(NarInfoHashNixBase32('') = '', 'порожн╕й вх╕д -> порожн╕й результат');
  Check(NarInfoHashNixBase32('abc') = '', 'короткий вх╕д -> порожн╕й результат');
  Check(NarInfoHashNixBase32(StringOfChar('z', 64)) = '',
        'неш╕стнадцятковий вх╕д -> порожн╕й результат');

  { 5. Детерм╕нован╕сть. }
  Check(NarInfoHashNixBase32(AbcSha256) = NarInfoHashNixBase32(AbcSha256),
        'той самий вх╕д да╓ той самий результат');

  WriteLn('bazar_narinfo selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
