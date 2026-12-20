{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{
  Native FPC command-line interface for Guix-compatible narinfo signing.

  keygen: create an exclusive Ed25519-curve ECDSA key pair via libgcrypt.
  sign:   sign the canonical narinfo prefix and write the signed record to stdout.
  The private key is never printed or copied to an artifact.
}
program bazar_sign;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_guix_signature;

procedure Usage;
begin
  WriteLn(StdErr, 'Базар signing tools (FPC)');
  WriteLn(StdErr, '  bazar-sign keygen --private PATH --public PATH');
  WriteLn(StdErr, '  bazar-sign sign --key PATH --label NAME --input NARINFO');
  WriteLn(StdErr, '  bazar-sign --help');
end;

function ReadNarInfo(const Path: string; out Text: RawByteString;
  out ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > 1024 * 1024) then
      begin
        ErrorText := 'вх╕дний narinfo ма╓ бути в межах 1..1048576 байт╕в';
        Exit;
      end;
      SetLength(Text, F.Size);
      F.ReadBuffer(Text[1], Length(Text));
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати narinfo: ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function RequiredValue(const ArgName: string; var I: LongInt;
  out Value: string; out ErrorText: string): Boolean;
begin
  Result := False;
  Value := '';
  if I >= ParamCount then
  begin
    ErrorText := 'нема╓ значення для ' + ArgName;
    Exit;
  end;
  Inc(I);
  Value := ParamStr(I);
  if Value = '' then
  begin
    ErrorText := 'порожн╓ значення для ' + ArgName;
    Exit;
  end;
  Result := True;
end;

function RunKeygen: LongInt;
var
  PrivatePath, PublicPath, ErrorText: string;
  I: LongInt;
begin
  Result := 2;
  PrivatePath := '';
  PublicPath := '';
  I := 2;
  while I <= ParamCount do
  begin
    if ParamStr(I) = '--private' then
    begin
      if PrivatePath <> '' then
      begin
        WriteLn(StdErr, 'bazar-sign: --private можна вказати лише один раз');
        Exit;
      end;
      if not RequiredValue('--private', I, PrivatePath, ErrorText) then
      begin
        WriteLn(StdErr, 'bazar-sign: ', ErrorText);
        Exit;
      end;
    end
    else if ParamStr(I) = '--public' then
    begin
      if PublicPath <> '' then
      begin
        WriteLn(StdErr, 'bazar-sign: --public можна вказати лише один раз');
        Exit;
      end;
      if not RequiredValue('--public', I, PublicPath, ErrorText) then
      begin
        WriteLn(StdErr, 'bazar-sign: ', ErrorText);
        Exit;
      end;
    end
    else
    begin
      WriteLn(StdErr, 'bazar-sign: нев╕домий аргумент ', ParamStr(I));
      Exit;
    end;
    Inc(I);
  end;

  if (PrivatePath = '') or (PublicPath = '') then
  begin
    Usage;
    Exit;
  end;
  if not GenerateGuixSigningKeyPair(PrivatePath, PublicPath, ErrorText) then
  begin
    WriteLn(StdErr, 'bazar-sign keygen: ', ErrorText);
    Exit(1);
  end;

  WriteLn(StdErr, 'bazar-sign: створено Guix signing key pair');
  Result := 0;
end;

function RunSign: LongInt;
var
  KeyPath, KeyLabel, InputPath, ErrorText: string;
  InputText, SignedText: RawByteString;
  I: LongInt;
begin
  Result := 2;
  KeyPath := '';
  KeyLabel := '';
  InputPath := '';
  I := 2;
  while I <= ParamCount do
  begin
    if ParamStr(I) = '--key' then
    begin
      if KeyPath <> '' then
      begin
        WriteLn(StdErr, 'bazar-sign: --key можна вказати лише один раз');
        Exit;
      end;
      if not RequiredValue('--key', I, KeyPath, ErrorText) then
      begin
        WriteLn(StdErr, 'bazar-sign: ', ErrorText);
        Exit;
      end;
    end
    else if ParamStr(I) = '--label' then
    begin
      if KeyLabel <> '' then
      begin
        WriteLn(StdErr, 'bazar-sign: --label можна вказати лише один раз');
        Exit;
      end;
      if not RequiredValue('--label', I, KeyLabel, ErrorText) then
      begin
        WriteLn(StdErr, 'bazar-sign: ', ErrorText);
        Exit;
      end;
    end
    else if ParamStr(I) = '--input' then
    begin
      if InputPath <> '' then
      begin
        WriteLn(StdErr, 'bazar-sign: --input можна вказати лише один раз');
        Exit;
      end;
      if not RequiredValue('--input', I, InputPath, ErrorText) then
      begin
        WriteLn(StdErr, 'bazar-sign: ', ErrorText);
        Exit;
      end;
    end
    else
    begin
      WriteLn(StdErr, 'bazar-sign: нев╕домий аргумент ', ParamStr(I));
      Exit;
    end;
    Inc(I);
  end;

  if (KeyPath = '') or (KeyLabel = '') or (InputPath = '') then
  begin
    Usage;
    Exit;
  end;
  if not ReadNarInfo(InputPath, InputText, ErrorText) then
  begin
    WriteLn(StdErr, 'bazar-sign sign: ', ErrorText);
    Exit(1);
  end;
  if not SignGuixNarInfo(InputText, KeyPath, KeyLabel, SignedText, ErrorText) then
  begin
    WriteLn(StdErr, 'bazar-sign sign: ', ErrorText);
    Exit(1);
  end;

  { The narinfo is public metadata. Keep stdout byte-exact: the final LF is
    already part of SignedText and an additional WriteLn would change bytes. }
  Write(SignedText);
  Result := 0;
end;

begin
  if (ParamCount = 0) or (ParamStr(1) = '--help') or
     (ParamStr(1) = '-h') then
  begin
    Usage;
    if ParamCount = 0 then
      Halt(2)
    else
      Halt(0);
  end;

  if ParamStr(1) = 'keygen' then
    Halt(RunKeygen)
  else if ParamStr(1) = 'sign' then
    Halt(RunSign)
  else
  begin
    Usage;
    Halt(2);
  end;
end.
