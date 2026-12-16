{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{$mode objfpc}{$H+}{$Q-}{$R-}
program vy_bazar_trust_host_selftest;

uses
  SysUtils, Classes, BaseUnix, bazar_nar, bazar_trust_store,
  vy_bazar_trust_host;

const
  SignerKey = 'owner-release';
  KeyFingerprint =
    'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

var
  Root, PackageDir, PackageId, PackageHash: string;
  SignerName, Fingerprint, ErrorText: string;
  Checks, Failures: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

procedure WriteText(const Path, Value: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Value <> '' then
      F.WriteBuffer(Value[1], Length(Value));
  finally
    F.Free;
  end;
end;

function MakeTempRoot: string;
var
  I: LongInt;
  Candidate: string;
begin
  for I := 0 to 99 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'wsm-ui-bazar-trust-' + IntToStr(GetProcessID) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create('cannot create host trust selftest directory');
end;

begin
  Checks := 0;
  Failures := 0;
  Root := MakeTempRoot;
  PackageDir := IncludeTrailingPathDelimiter(Root) + 'tree-package';
  try
    if not ForceDirectories(PackageDir) then
      raise Exception.Create('cannot create package fixture');
    WriteText(IncludeTrailingPathDelimiter(PackageDir) + 'payload.txt',
      'signed bytes' + #10);
    PackageHash := NarHash(PackageDir);
    PackageId := 'tree-1.0-' + Copy(PackageHash, 1, 7);

    Check('відсутній receipt не вигадує підписанта',
      (not DeskPackageReadBazarTrust(Root, PackageId, PackageDir,
        SignerName, Fingerprint, ErrorText)) and
      (ErrorText = '') and (SignerName = '') and (Fingerprint = ''));

    Check('Bazar створює fixture receipt поза NAR tree',
      WritePackageTrustReceipt(Root, PackageId, PackageHash, SignerKey,
        KeyFingerprint, ErrorText));

    Check('host bridge повертає підписанта лише для точного NAR hash',
      DeskPackageReadBazarTrust(Root, PackageId, PackageDir,
        SignerName, Fingerprint, ErrorText) and
      (SignerName = SignerKey) and (Fingerprint = KeyFingerprint));

    WriteText(IncludeTrailingPathDelimiter(PackageDir) + 'payload.txt',
      'modified bytes' + #10);
    Check('host bridge відхиляє змінений package tree',
      (not DeskPackageReadBazarTrust(Root, PackageId, PackageDir,
        SignerName, Fingerprint, ErrorText)) and
      (ErrorText <> '') and (SignerName = '') and (Fingerprint = ''));

    WriteLn;
    WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
    if Failures > 0 then
      Halt(1);
    WriteLn('РЕЗУЛЬТАТ: OK');
  finally
    RemoveTree(PackageDir);
    DeleteFile(IncludeTrailingPathDelimiter(Root) + '.bazar' + PathDelim +
      'trust' + PathDelim + PackageId + '.trust');
    RemoveDir(IncludeTrailingPathDelimiter(Root) + '.bazar' + PathDelim + 'trust');
    RemoveDir(IncludeTrailingPathDelimiter(Root) + '.bazar');
    RemoveDir(Root);
  end;
end.
