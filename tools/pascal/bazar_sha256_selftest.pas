{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_sha256 на стандартних векторах FIPS 180-4.
  Якщо дайджест не зб╕га╓ться з опубл╕кованим - реал╕зац╕я зламана. }
program bazar_sha256_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_sha256;

const
  { Порожн╕й рядок. }
  EmptyDigest = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  { "abc". }
  AbcDigest   = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
  { "The quick brown fox jumps over the lazy dog". }
  FoxDigest   = 'd7a8fbb307d7809469ca9abcb0082e4f8d5651e46d3cdb762d02d0bf37c9e592';
  { 64 однаков╕ л╕тери "a". }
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

var
  M: TMemoryStream;
  FromStream: string;
begin
  Failures := 0;

  { 1. Порожн╕й рядок. }
  Check(Sha256String('') = EmptyDigest, 'SHA-256 порожнього рядка');

  { 2. Класичний короткий вектор. }
  Check(Sha256String('abc') = AbcDigest, 'SHA-256 "abc"');

  { 3. Довший рядок, що перетина╓ межу блоку. }
  Check(Sha256String('The quick brown fox jumps over the lazy dog') = FoxDigest,
        'SHA-256 "quick brown fox"');

  { 4. Р╕вно один блок ╕з повтор╕в - перев╕ря╓ доповнення. }
  Check(Sha256String(LongA) = LongADigest, 'SHA-256 ш╕стдесяти чотирьох "a"');

  { 5. Довжина дайджесту завжди 64 ш╕стнадцятков╕ символи. }
  Check(Length(Sha256String('')) = 64, 'довжина дайджесту 64');
  Check(Length(Sha256String('будь-що')) = 64, 'довжина дайджесту 64 для дов╕льного');

  { 6. Потоковий ╕ рядковий вар╕анти дають те саме. }
  M := TMemoryStream.Create;
  try
    M.Position := 0;
    FromStream := Sha256Stream(M);
  finally
    M.Free;
  end;
  Check(FromStream = EmptyDigest, 'порожн╕й пот╕к да╓ дайджест порожнеч╕');

  WriteLn('bazar_sha256 selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
