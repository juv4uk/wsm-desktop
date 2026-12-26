{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест NarInfoRender: NAR і transport hashes/sizes, canonical fields,
  bounded input та захист від CR/LF injection. }
program bazar_narinfo_render_selftest;

{$mode fpc}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_narinfo, bazar_narinfo_render, cwstring, wsm_utf8_locale;

const
  Sha256Empty = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  Sha256Abc   = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
  StoreA = '/gnu/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-x';
  RefB = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-y';
  RefC = 'cccccccccccccccccccccccccccccccc-z';

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function RenderZstd(const FileHash, NarHash: string;
  FileSize, NarSize: QWord; const References: array of string): string;
begin
  Result := NarInfoRender(StoreA, 'nar/zstd/abc', 'zstd',
    FileHash, NarHash, FileSize, NarSize, References);
end;

procedure TestRoundTrip;
var
  Text, Err: string;
begin
  Text := RenderZstd(Sha256Abc, Sha256Empty, 4321, 1234, [RefB]);
  Check(Text <> '', 'рендер не порожній');
  Check(NarInfoMatches(Text, Sha256Empty, 1234, Err),
    'NarHash/NarSize NAR звіряються: ' + Err);
  Check(Pos('FileHash: sha256:' + NarInfoHashNixBase32(Sha256Abc), Text) > 0,
    'FileHash відповідає compressed transport bytes');
  Check(Pos('FileSize: 4321' + #10, Text) > 0,
    'FileSize відповідає compressed transport bytes');
end;

procedure TestFieldsAndCanonicalReferences;
var
  Text: string;
  PStore, PNarHash, PNarSize, PRefs, PUrl, PCompression, PFileHash, PFileSize: SizeInt;
begin
  Text := NarInfoRender(StoreA, 'nar/zstd/abc', 'zstd',
    Sha256Abc, Sha256Empty, 4321, 1234, [RefC, RefB]);
  PStore := Pos('StorePath: ', Text);
  PNarHash := Pos('NarHash: ', Text);
  PNarSize := Pos('NarSize: ', Text);
  PRefs := Pos('References: ', Text);
  PUrl := Pos('URL: ', Text);
  PCompression := Pos('Compression: ', Text);
  PFileHash := Pos('FileHash: ', Text);
  PFileSize := Pos('FileSize: ', Text);

  Check(PStore = 1, 'StorePath першим рядком');
  Check((PNarHash > PStore) and (PNarSize > PNarHash) and
    (PRefs > PNarSize) and (PUrl > PRefs) and
    (PCompression > PUrl) and (PFileHash > PCompression) and
    (PFileSize > PFileHash),
    'signed fields перед transport metadata у Guix-порядку');
  Check(Pos('References: ' + RefB + ' ' + RefC + #10, Text) > 0,
    'References валідовані й канонічно відсортовані');
  Check(Pos('FileHash: sha256:' + NarInfoHashNixBase32(Sha256Abc), Text) > 0,
    'FileHash записаний у Nix base32');
  Check(Pos('NarHash: sha256:' + NarInfoHashNixBase32(Sha256Empty), Text) > 0,
    'NarHash записаний окремо від FileHash');
  Check(Pos('Signature:', Text) = 0, 'генератор не вигадує Signature');
  Check(Text = NarInfoRender(StoreA, 'nar/zstd/abc', 'zstd',
    Sha256Abc, Sha256Empty, 4321, 1234, [RefB, RefC]),
    'однаковий набір References дає однакові байти');
end;

procedure TestRejectsBadInput;
begin
  Check(NarInfoRender('', 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'без StorePath відмова');
  Check(NarInfoRender('/gnu/store/x', 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'неканонічний StorePath відмова');
  Check(NarInfoRender(StoreA + #10 + 'Signature: forged',
    'nar/a.nar', 'none', Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'CR/LF injection у StorePath відхиляється');
  Check(NarInfoRender(StoreA, '', 'none',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'без URL відмова');
  Check(NarInfoRender(StoreA, 'nar/../escape.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'URL traversal відхиляється');
  Check(NarInfoRender(StoreA, 'nar//empty.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'порожній сегмент URL відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar' + #10 + 'Signature: forged',
    'none', Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'CR/LF injection у URL відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', '',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'без Compression відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'zstd' + #10 + 'Signature: forged',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'CR/LF injection у Compression відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'made-up',
    Sha256Empty, Sha256Empty, 1, 1, []) = '',
    'невідомий compression відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'lzip',
    Sha256Empty, Sha256Empty, 1, 1, []) <> '',
    'реальний Guix compression lzip підтримується');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'zstd',
    'abc', Sha256Empty, 1, 1, []) = '',
    'хибний FileHash відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'zstd',
    Sha256Empty, 'abc', 1, 1, []) = '',
    'хибний NarHash відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Abc, 1, 1, []) = '',
    'Compression none відхиляє різні FileHash/NarHash');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 2, []) = '',
    'Compression none відхиляє різні FileSize/NarSize');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, ['not-a-store-reference']) = '',
    'невалідний References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, [RefB + #10 + 'Signature: forged']) = '',
    'CR/LF injection у References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, ['']) = '',
    'порожній елемент References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, Sha256Empty, 1, 1, [RefB, RefB]) = '',
    'дубль References відхиляється');
end;

procedure TestEmptyReferences;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/abc.nar', 'none',
    Sha256Abc, Sha256Abc, 0, 0, []);
  Check(Text <> '', 'без references теж рендериться');
  Check(NarInfoMatches(Text, Sha256Abc, 0, Err),
    'порожні references звіряються: ' + Err);
end;

procedure TestMismatchRejected;
var
  Text, Err: string;
begin
  Text := RenderZstd(Sha256Abc, Sha256Empty, 4321, 100, []);
  Check(not NarInfoMatches(Text, Sha256Empty, 101, Err),
    'інший NarSize відхиляється');
  Check(not NarInfoMatches(Text, Sha256Abc, 100, Err),
    'інший NarHash відхиляється');
end;

procedure TestUnsignedSizes;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/none/large', 'none',
    Sha256Empty, Sha256Empty, High(QWord), High(QWord), []);
  Check(Pos('FileSize: 18446744073709551615' + #10, Text) > 0,
    'FileSize High(QWord) друкується без знакового переповнення');
  Check(Pos('NarSize: 18446744073709551615' + #10, Text) > 0,
    'NarSize High(QWord) друкується без знакового переповнення');
  Check(NarInfoMatches(Text, Sha256Empty, High(QWord), Err),
    'NarSize High(QWord) round-trip: ' + Err);
end;

begin
  TestRoundTrip;
  TestFieldsAndCanonicalReferences;
  TestRejectsBadInput;
  TestEmptyReferences;
  TestMismatchRejected;
  TestUnsignedSizes;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('BAZAR_NARINFO_RENDER_SELFTEST_OK');
end.
