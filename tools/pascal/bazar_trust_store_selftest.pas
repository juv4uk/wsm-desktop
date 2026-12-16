{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{$mode objfpc}{$H+}{$Q-}{$R-}
program bazar_trust_store_selftest;

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_trust_store;

const
  PackageId = 'demo-1.0-0123456';
  PackageHash = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  KeyHash = 'fedcba9876543210fedcba9876543210fedcba9876543210fedcba9876543210';

var
  Root, TrustDir, ReceiptPath, FifoReceiptPath, Signer, Fingerprint, ErrorText: string;
  PackageDir, DirPackageId, DirHash: string;
  Passed: Integer;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
    raise Exception.Create('FAIL: ' + Name);
  Inc(Passed);
  WriteLn('PASS: ', Name);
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
  I: Integer;
  Candidate: string;
begin
  for I := 0 to 99 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'bazar-trust-store-' + IntToStr(GetProcessID) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create('cannot create trust-store selftest directory');
end;

begin
  Passed := 0;
  Root := MakeTempRoot;
  TrustDir := IncludeTrailingPathDelimiter(Root) + '.bazar' + PathDelim + 'trust';
  ReceiptPath := IncludeTrailingPathDelimiter(TrustDir) + PackageId + '.trust';
  try
    Check(PackageTrustSignerNameValid('owner-release'),
      'trusted key name accepts a simple basename');
    Check(not PackageTrustSignerNameValid('../outside'),
      'trusted key name rejects path traversal');
    Check(WritePackageTrustReceipt(Root, PackageId, PackageHash,
      'owner-release', KeyHash, ErrorText),
      'verified signer receipt is written outside package contents: ' + ErrorText);
    Check(ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText),
      'receipt reads back for the exact package hash: ' + ErrorText);
    Check((Signer = 'owner-release') and (Fingerprint = KeyHash),
      'receipt exposes trusted key name and its SHA-256 fingerprint');
    Check(not ReadPackageTrustReceipt(Root, PackageId,
      '1123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      Signer, Fingerprint, ErrorText) and
      (Pos('короткий хеш ID', ErrorText) > 0),
      'receipt refuses a Nar hash that no longer matches the package ID');
    Check(not WritePackageTrustReceipt(Root, 'demo-1.0-fffffff', PackageHash,
      'owner-release', KeyHash, ErrorText) and
      (Pos('короткий хеш ID', ErrorText) > 0),
      'receipt refuses an ID whose content suffix does not match its full hash');
    Check(not WritePackageTrustReceipt(Root, '../escape', PackageHash,
      'owner-release', KeyHash, ErrorText),
      'package ID path traversal is refused');

    PackageDir := IncludeTrailingPathDelimiter(Root) + 'tree-package';
    if not ForceDirectories(PackageDir) then
      raise Exception.Create('cannot create package directory fixture');
    WriteText(IncludeTrailingPathDelimiter(PackageDir) + 'payload.txt', 'signed bytes' + #10);
    DirHash := NarHash(PackageDir);
    DirPackageId := 'tree-1.0-' + Copy(DirHash, 1, 7);
    Check(not ReadPackageTrustReceiptForDir(Root, DirPackageId, PackageDir,
      Signer, Fingerprint, ErrorText) and (ErrorText = ''),
      'directory reader reports absent receipt without inventing a signature failure');
    Check(WritePackageTrustReceipt(Root, DirPackageId, DirHash,
      'owner-release', KeyHash, ErrorText),
      'directory receipt binds the canonical NAR hash: ' + ErrorText);
    Check(ReadPackageTrustReceiptForDir(Root, DirPackageId, PackageDir,
      Signer, Fingerprint, ErrorText) and (Signer = 'owner-release'),
      'read-only directory API confirms exact installed NAR contents: ' + ErrorText);
    WriteText(IncludeTrailingPathDelimiter(PackageDir) + 'payload.txt', 'changed bytes' + #10);
    Check(not ReadPackageTrustReceiptForDir(Root, DirPackageId, PackageDir,
      Signer, Fingerprint, ErrorText) and (Pos('короткий хеш ID', ErrorText) > 0),
      'directory API refuses changed package contents');

{$IFDEF UNIX}
    Check(fpChmod(PChar(TrustDir), &777) = 0,
      'make trust directory writable for negative test');
    Check(not ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText) and (ErrorText <> ''),
      'group/world-writable trust directory is rejected');
    Check(fpChmod(PChar(TrustDir), &755) = 0,
      'restore trust directory permissions');

    Check(fpChmod(PChar(ReceiptPath), &666) = 0,
      'make receipt writable for negative test');
    Check(not ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText) and (ErrorText <> ''),
      'group/world-writable receipt is rejected');
    Check(fpChmod(PChar(ReceiptPath), &644) = 0,
      'restore receipt permissions');

    DeleteFile(ReceiptPath);
    Check(fpSymlink(PChar(ReceiptPath + '.target'), PChar(ReceiptPath)) = 0,
      'create symlink receipt fixture');
    WriteText(ReceiptPath + '.target',
      'WSM-Bazar-Trust: 1' + #10 +
      'Package-Id: ' + PackageId + #10 +
      'Nar-SHA256: ' + PackageHash + #10 +
      'Signer-Key: owner-release' + #10 +
      'Signer-Key-SHA256: ' + KeyHash + #10);
    Check(not ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText) and (ErrorText <> '') and
      (Signer = '') and (Fingerprint = ''),
      'symlink to an otherwise valid receipt is refused without following it');
    fpUnlink(PChar(ReceiptPath));
    DeleteFile(ReceiptPath + '.target');

    FifoReceiptPath := ReceiptPath + '.fifo';
    if fpMkFifo(PChar(FifoReceiptPath), &600) <> 0 then
      raise Exception.Create('cannot create FIFO receipt fixture');
    Check(not ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText) and (ErrorText <> '') and
      (Signer = '') and (Fingerprint = ''),
      'FIFO receipt is rejected without blocking or exposing signer data');
    fpUnlink(PChar(FifoReceiptPath));
{$ENDIF}

    Check(WritePackageTrustReceipt(Root, PackageId, PackageHash,
      'owner-release', KeyHash, ErrorText),
      'a valid receipt can be rewritten after a rejected symlink');
    WriteText(ReceiptPath, 'tampered' + #10);
    Check(not ReadPackageTrustReceipt(Root, PackageId, PackageHash,
      Signer, Fingerprint, ErrorText) and (ErrorText <> ''),
      'tampered receipt fields are rejected');

    WriteLn('OK: ', Passed, ' Bazar trust-store checks');
  finally
    DeleteFile(ReceiptPath);
    DeleteFile(ReceiptPath + '.target');
{$IFDEF UNIX}
    fpUnlink(PChar(ReceiptPath + '.fifo'));
{$ENDIF}
    RemoveDir(TrustDir);
    RemoveDir(IncludeTrailingPathDelimiter(Root) + '.bazar');
    RemoveDir(Root);
  end;
end.
