{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Інтеграційний самотест FPC keygen/sign Guix narinfo через libgcrypt. }
program bazar_guix_signature_sign_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_guix_signature, bazar_narinfo
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF}, cwstring, wsm_utf8_locale;

const
  EmptySha256 = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  StorePath = '/gnu/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-bazar-sign-selftest';

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;
  TempRoot, PrivatePath, PublicPath, Body, Signed, SignedAgain: RawByteString;
  Signer, ErrorText: string;
  Altered: RawByteString;
  Hex: RawByteString;
{$IFDEF UNIX}
  StatBuf: Stat;
{$ENDIF}

procedure Check(const Condition: Boolean; const Name: string);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function BuildNarInfo: RawByteString;
var
  HashNix32: string;
begin
  HashNix32 := NarInfoHashNixBase32(EmptySha256);
  Result :=
    'StorePath: ' + StorePath + #10 +
    'NarHash: sha256:' + HashNix32 + #10 +
    'NarSize: 0' + #10 +
    'References: ' + #10 +
    'URL: nar/none/bazar-sign-selftest.nar' + #10 +
    'Compression: none' + #10 +
    'FileHash: sha256:' + HashNix32 + #10 +
    'FileSize: 0' + #10;
end;

begin
  TempRoot := GetTempDir(False) + 'bazar-guix-sign-' +
    IntToStr(Int64(GetTickCount64));
  if not ForceDirectories(string(TempRoot)) then
  begin
    WriteLn(StdErr, 'не вдалося створити тимчасову теку');
    Halt(2);
  end;
  PrivatePath := IncludeTrailingPathDelimiter(TempRoot) + 'signing-key.sec';
  PublicPath := IncludeTrailingPathDelimiter(TempRoot) + 'signing-key.pub';

  { У FPC mode немає try..finally (#3417): прибирання в кінці тіла. }
  begin
    Check(GenerateGuixSigningKeyPair(PrivatePath, PublicPath, ErrorText),
      'libgcrypt генерує Guix key pair: ' + ErrorText);
    if not FileExists(string(PrivatePath)) or not FileExists(string(PublicPath)) then
    begin
      WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures + 1]));
      Halt(1);
    end;

    Check(not GenerateGuixSigningKeyPair(PrivatePath, PublicPath, ErrorText),
      'keygen відмовляється перезаписувати наявну пару');
    Body := BuildNarInfo;
    Check(SignGuixNarInfo(Body, PrivatePath, 'bazar-selftest',
      Signed, ErrorText), 'підписує narinfo: ' + ErrorText);
    Check(Pos('Signature: 1;bazar-selftest;', Signed) > 0,
      'Signature має Guix формат 1;key;base64');
    Check(Pos('References: ' + #10, Signed) < Pos('Signature:', Signed),
      'підпис розташований після References');
    Check(Pos('Signature:', Signed) < Pos('URL:', Signed),
      'transport metadata після Signature');
    Check(VerifyGuixNarInfoSignature(Signed, TempRoot, Signer, ErrorText),
      'підпис проходить незалежний trusted-key verifier: ' + ErrorText);
    Check(Signer = 'signing-key',
      'verifier визначає точну назву довіреного ключа');

    Check(SignGuixNarInfo(Body, PrivatePath, 'bazar-selftest',
      SignedAgain, ErrorText), 'повторне підписання успішне: ' + ErrorText);
    Check(SignedAgain = Signed,
      'RFC6979 дає детермінований підпис для однакових байтів');
    Check(not SignGuixNarInfo(Body, PrivatePath, 'bad;label',
      Altered, ErrorText), 'небезпечна назва ключа відхиляється');
    Check(not SignGuixNarInfo(Signed, PrivatePath, 'bazar-selftest',
      Altered, ErrorText), 'вхід із наявним Signature відхиляється');

    Altered := StringReplace(Signed, 'NarSize: 0', 'NarSize: 1', []);
    Check(not VerifyGuixNarInfoSignature(Altered, TempRoot, Signer, ErrorText),
      'зміна підписаного NarSize робить підпис недійсним');

    { URL is deliberately outside the signed prefix, matching Guix narinfo.
      Changing it must not invalidate the store-object signature. }
    Altered := StringReplace(Signed, 'nar/none/bazar-sign-selftest.nar',
      'nar/elsewhere/relocated.nar', []);
    Check(VerifyGuixNarInfoSignature(Altered, TempRoot, Signer, ErrorText),
      'transport URL після Signature не входить до підписаного префікса');

{$IFDEF UNIX}
    Check((fpLStat(PChar(PrivatePath), StatBuf) = 0) and
      ((StatBuf.st_mode and &0777) = &0400),
      'приватний ключ має режим 0400');
    Check((fpLStat(PChar(PublicPath), StatBuf) = 0) and
      ((StatBuf.st_mode and &0777) = &0444),
      'публічний ключ має режим 0444');
{$ENDIF}

    { Друковані байти libgcrypt показує не як #hex#; саме на цьому підпис і ключ
      раз на кілька тисяч спроб не читались. }
    Check(GcryptFieldHex('(sig-val (ecdsa (r #' +
      '4141414141414141414141414141414141414141414141414141414141414141#)))',
      'r', 1, Hex) and
      (Hex = '4141414141414141414141414141414141414141414141414141414141414141'),
      'значення з друкованих байтів читається як байти');
    Check(GcryptFieldHex('(r #0A41#)', 'r', 1, Hex) and
      (Hex = '000000000000000000000000000000000000000000000000000000000000' +
       '0A41'), 'коротке значення доповнюється нулями зліва');
    Check(not GcryptFieldHex('(q #0A41#)', 'q', 32, Hex),
      'коротший за 32 байти ключ q відхиляється');
    Check(not GcryptFieldHex('(r #41#)', 's', 1, Hex),
      'відсутнє поле не читається');

    WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
    if Failures > 0 then
      Halt(1);
    WriteLn('BAZAR_GUIX_SIGNATURE_SIGN_SELFTEST_OK');
  end;
  DeleteFile(string(PrivatePath));
  DeleteFile(string(PublicPath));
  RemoveDir(string(TempRoot));
end.
