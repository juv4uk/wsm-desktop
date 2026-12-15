{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{$mode objfpc}{$H+}{$Q-}{$R-}
program bazar_guix_signature_selftest;

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_guix_signature;

const
  NarInfoBody: RawByteString =
    'StorePath: /gnu/store/test-example' + #10 +
    'NarHash: sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef' + #10 +
    'NarSize: 12' + #10 +
    'References: ' + #10;

  { Deterministic RFC6979 Guix-compatible ECDSA/Ed25519 fixture.
    This is a locally generated conformance fixture, NOT a published WSM cache
    narinfo. Its S-expression was independently accepted by libgcrypt 1.11.0. }
  ValidSignatureBase64 =
    'KHNpZ25hdHVyZSAKIChkYXRhIAogIChmbGFncyByZmM2OTc5KQogIChoYXNoIHNoYTI1NiAjMUNCMUJDMjhDNDIzMkM2NENBOUU3OUFGMDc3RjIwMDQ0NjdDODc3NzNEM0VFODhFOTE2MUE0NDkzQTlEREU1MyMpCiAgKQogKHNpZy12YWwgCiAgKGVjZHNhIAogICAociAjMDJFNkMwNEMyQjVCNjc0MUYxNUREQzFEQzQyMzUxRjMxRjFCNENEMkM4RDE1OERCODVGRkRDMUM0NThDMkFDMCMpCiAgIChzICMwODg1NDhDRTIyRTFCQUE5Mjc3MkY0QkIxNzQ0ODI3NjRGM0RGRTZGNzg2MEYwOTEwNDc3MDMxMkE2MzIyRTc0IykKICAgKQogICkKIChwdWJsaWMta2V5IAogIChlY2MgCiAgIChjdXJ2ZSBFZDI1NTE5KQogICAocSAjNDhEOUVDRDgyNUUwQjcxN0Q1NTYyNTBDQjNEQjdFQ0IzRjFCQTY4QTk1NUFBNENGN0JFQTI4OTA5N0RGNDAzQyMpCiAgICkKICApCiApCg==';

  BadSignatureBase64 =
    'KHNpZ25hdHVyZSAKIChkYXRhIAogIChmbGFncyByZmM2OTc5KQogIChoYXNoIHNoYTI1NiAjMUNCMUJDMjhDNDIzMkM2NENBOUU3OUFGMDc3RjIwMDQ0NjdDODc3NzNEM0VFODhFOTE2MUE0NDkzQTlEREU1MyMpCiAgKQogKHNpZy12YWwgCiAgKGVjZHNhIAogICAociAjMDJFNkMwNEMyQjVCNjc0MUYxNUREQzFEQzQyMzUxRjMxRjFCNENEMkM4RDE1OERCODVGRkRDMUM0NThDMkFDMCMpCiAgIChzICMwODg1NDhDRTIyRTFCQUE5Mjc3MkY0QkIxNzQ0ODI3NjRGM0RGRTZGNzg2MEYwOTEwNDc3MDMxMkE2MzIyRTcwIykKICAgKQogICkKIChwdWJsaWMta2V5IAogIChlY2MgCiAgIChjdXJ2ZSBFZDI1NTE5KQogICAocSAjNDhEOUVDRDgyNUUwQjcxN0Q1NTYyNTBDQjNEQjdFQ0IzRjFCQTY4QTk1NUFBNENGN0JFQTI4OTA5N0RGNDAzQyMpCiAgICkKICApCiApCg==';

  TrustedPublicKey =
    '(public-key ' + #10 +
    ' (ecc ' + #10 +
    '  (curve Ed25519)' + #10 +
    '  (q #48D9ECD825E0B717D556250CB3DB7ECB3F1BA68A955AA4CF7BEA289097DF403C#)' + #10 +
    '  )' + #10 +
    ' )' + #10;

  OtherPublicKey =
    '(public-key ' + #10 +
    ' (ecc ' + #10 +
    '  (curve Ed25519)' + #10 +
    '  (q #48D9ECD825E0B717D556250CB3DB7ECB3F1BA68A955AA4CF7BEA289097DF403D#)' + #10 +
    '  )' + #10 +
    ' )' + #10;

var
  TestRoot, KeyDir, KeyPath, KeyDirAlias, UnsafeDir, FifoPath: string;
  Passed: Integer;
  Signer, ErrorText: string;
  NarInfo: RawByteString;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
    raise Exception.Create('FAIL: ' + Name);
  Inc(Passed);
  WriteLn('PASS: ', Name);
end;

procedure WriteText(const Path: string; const Value: RawByteString);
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
      'bazar-guix-signature-' + IntToStr(GetProcessID) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create('cannot create temporary selftest directory');
end;

function WithSignature(const Body, B64: RawByteString): RawByteString;
begin
  { Deliberately spoof the untrusted label: only the trusted key filename
    may become the reported signer identity. }
  Result := Body + 'Signature: 1;spoofed-label;' + B64 + #10;
end;

begin
  Passed := 0;
  TestRoot := MakeTempRoot;
  KeyDir := IncludeTrailingPathDelimiter(TestRoot) + 'trusted';
  KeyPath := IncludeTrailingPathDelimiter(KeyDir) + 'owner-release.pub';
  try
    if not CreateDir(KeyDir) then
      raise Exception.Create('cannot create trusted-key test directory');
    WriteText(KeyPath, TrustedPublicKey);

    NarInfo := WithSignature(NarInfoBody, ValidSignatureBase64);
    Signer := '';
    ErrorText := '';
    Check(VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'valid Guix signature accepted by an explicit trusted key');
    Check(Signer = 'owner-release',
      'reported signer comes from the trusted key filename, not Signature label');

{$IFDEF UNIX}
    { A writable key directory or key file is not a trust store. }
    UnsafeDir := IncludeTrailingPathDelimiter(TestRoot) + 'writable-trust';
    if not CreateDir(UnsafeDir) then
      raise Exception.Create('cannot create writable trust directory fixture');
    WriteText(IncludeTrailingPathDelimiter(UnsafeDir) + 'owner.pub', TrustedPublicKey);
    if fpChmod(PChar(UnsafeDir), &777) <> 0 then
      raise Exception.Create('cannot make trust directory world-writable');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, UnsafeDir, Signer, ErrorText),
      'group/world-writable trusted-key directory is rejected');
    fpChmod(PChar(UnsafeDir), &700);
    DeleteFile(IncludeTrailingPathDelimiter(UnsafeDir) + 'owner.pub');
    RemoveDir(UnsafeDir);

    if fpChmod(PChar(KeyPath), &666) <> 0 then
      raise Exception.Create('cannot make trusted-key fixture world-writable');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'group/world-writable trusted public key is rejected');
    fpChmod(PChar(KeyPath), &644);
{$ENDIF}

{$IFDEF UNIX}
    { Keep a valid key outside the *.pub glob so the only candidate is a symlink. }
    if not RenameFile(KeyPath, KeyPath + '.backup') then
      raise Exception.Create('cannot isolate trusted-key symlink fixture');
    if fpSymlink(PChar(KeyPath + '.backup'),
      PChar(IncludeTrailingPathDelimiter(KeyDir) + 'redirect.pub')) <> 0 then
      raise Exception.Create('cannot create trusted-key symlink fixture');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'symlinked trusted public keys are rejected');
    DeleteFile(IncludeTrailingPathDelimiter(KeyDir) + 'redirect.pub');
    if not RenameFile(KeyPath + '.backup', KeyPath) then
      raise Exception.Create('cannot restore trusted-key fixture');

    KeyDirAlias := IncludeTrailingPathDelimiter(TestRoot) + 'trusted-alias';
    if fpSymlink(PChar(KeyDir), PChar(KeyDirAlias)) <> 0 then
      raise Exception.Create('cannot create trusted-directory symlink fixture');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDirAlias, Signer, ErrorText),
      'symlinked trusted-key directories are rejected');
    DeleteFile(KeyDirAlias);

    { FIFO matches *.pub but must be rejected before the reader opens it. }
    if not RenameFile(KeyPath, KeyPath + '.backup') then
      raise Exception.Create('cannot isolate trusted key for FIFO fixture');
    FifoPath := IncludeTrailingPathDelimiter(KeyDir) + 'blocked.pub';
    if fpMkFifo(PChar(FifoPath), &600) <> 0 then
      raise Exception.Create('cannot create trusted-key FIFO fixture');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'FIFO trusted public keys are rejected without blocking');
    fpUnlink(PChar(FifoPath));
    if not RenameFile(KeyPath + '.backup', KeyPath) then
      raise Exception.Create('cannot restore trusted key after FIFO fixture');
{$ENDIF}

    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(
      WithSignature(StringReplace(NarInfoBody, 'NarSize: 12', 'NarSize: 13', []),
        ValidSignatureBase64), KeyDir, Signer, ErrorText),
      'modified NarSize is rejected because signed narinfo bytes changed');

    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(
      WithSignature(StringReplace(NarInfoBody,
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        '1123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef', []),
        ValidSignatureBase64), KeyDir, Signer, ErrorText),
      'substituted NarHash is rejected because signed narinfo bytes changed');

    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(
      WithSignature(NarInfoBody, BadSignatureBase64), KeyDir, Signer, ErrorText),
      'cryptographically modified ECDSA s value is rejected');

    WriteText(KeyPath, OtherPublicKey);
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'signature key embedded in narinfo is not trusted unless already installed');

    WriteText(KeyPath, TrustedPublicKey);
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfoBody, KeyDir, Signer, ErrorText),
      'unsigned narinfo is rejected by the verifier');

    WriteText(KeyPath, '(private-key (ecc (curve Ed25519) (q #48D9ECD825E0B717D556250CB3DB7ECB3F1BA68A955AA4CF7BEA289097DF403C#) (d #00#)))');
    Signer := '';
    ErrorText := '';
    Check(not VerifyGuixNarInfoSignature(NarInfo, KeyDir, Signer, ErrorText),
      'private-key material is refused in the trusted public-key directory');

    WriteLn('OK: ', Passed, ' Bazar Guix signature checks');
  finally
    DeleteFile(KeyPath);
    RemoveDir(KeyDir);
    RemoveDir(TestRoot);
  end;
end.
