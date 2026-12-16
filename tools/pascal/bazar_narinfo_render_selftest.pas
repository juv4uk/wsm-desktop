{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест NarInfoRender: канонічні поля, bounded input і захист від
  ін'єкції в текстовий narinfo. Генератор перевіряється наявним parser API. }
program bazar_narinfo_render_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, bazar_narinfo, bazar_narinfo_render;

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

procedure TestRoundTrip;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/abc.nar.zst', 'zstd', Sha256Empty,
    1234, [RefB]);
  Check(Text <> '', 'рендер не порожній');
  Check(NarInfoMatches(Text, Sha256Empty, 1234, Err),
    'власний narinfo звіряється: ' + Err);
end;

procedure TestFieldsAndCanonicalReferences;
var
  Text: string;
begin
  { References є множиною: порядок входу не змінює байти виходу. }
  Text := NarInfoRender(StoreA, 'nar/abc.nar.zst', 'zstd', Sha256Empty,
    1234, [RefC, RefB]);
  Check(Pos('StorePath: ' + StoreA + #10, Text) = 1,
    'StorePath першим рядком');
  Check(Pos('URL: nar/abc.nar.zst' + #10, Text) > 0, 'URL на місці');
  Check(Pos('Compression: zstd' + #10, Text) > 0, 'Compression на місці');
  Check(Pos('NarSize: 1234' + #10, Text) > 0, 'NarSize на місці');
  Check(Pos('References: ' + RefB + ' ' + RefC + #10, Text) > 0,
    'References валідовані й канонічно відсортовані');
  Check(Pos('Signature:', Text) = 0, 'без рядка Signature');
  Check(Text = NarInfoRender(StoreA, 'nar/abc.nar.zst', 'zstd',
    Sha256Empty, 1234, [RefB, RefC]),
    'однаковий набір References дає однакові байти');
end;

procedure TestRejectsBadInput;
begin
  Check(NarInfoRender('', 'nar/a.nar', 'none', Sha256Empty, 1, []) = '',
    'без StorePath відмова');
  Check(NarInfoRender('/gnu/store/x', 'nar/a.nar', 'none',
    Sha256Empty, 1, []) = '', 'неканонічний StorePath відмова');
  Check(NarInfoRender(StoreA + #10 + 'Signature: forged',
    'nar/a.nar', 'none', Sha256Empty, 1, []) = '',
    'CR/LF injection у StorePath відхиляється');
  Check(NarInfoRender(StoreA, '', 'none', Sha256Empty, 1, []) = '',
    'без URL відмова');
  Check(NarInfoRender(StoreA, 'nar/../escape.nar', 'none',
    Sha256Empty, 1, []) = '', 'URL traversal відхиляється');
  Check(NarInfoRender(StoreA, 'nar//empty.nar', 'none',
    Sha256Empty, 1, []) = '', 'порожній сегмент URL відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar' + #10 + 'Signature: forged',
    'none', Sha256Empty, 1, []) = '', 'CR/LF injection у URL відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', '', Sha256Empty, 1, []) = '',
    'без Compression відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'zstd' + #10 + 'Signature: forged',
    Sha256Empty, 1, []) = '', 'CR/LF injection у Compression відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'made-up',
    Sha256Empty, 1, []) = '', 'невідомий алгоритм compression відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    'abc', 1, []) = '', 'хибний хеш відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    '', 1, []) = '', 'порожній хеш відмова');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, 1, ['not-a-store-reference']) = '',
    'невалідний References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, 1, [RefB + #10 + 'Signature: forged']) = '',
    'CR/LF injection у References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, 1, ['']) = '', 'порожній елемент References відхиляється');
  Check(NarInfoRender(StoreA, 'nar/a.nar', 'none',
    Sha256Empty, 1, [RefB, RefB]) = '', 'дубль References відхиляється');
end;

procedure TestEmptyReferences;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/abc.nar', 'none', Sha256Abc, 0, []);
  Check(Text <> '', 'без references теж рендериться');
  Check(NarInfoMatches(Text, Sha256Abc, 0, Err),
    'порожні references звіряються: ' + Err);
end;

procedure TestMismatchRejected;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/a.nar', 'none', Sha256Empty, 100, []);
  Check(not NarInfoMatches(Text, Sha256Empty, 101, Err),
    'інший розмір відхиляється');
  Check(not NarInfoMatches(Text, Sha256Abc, 100, Err),
    'інший хеш відхиляється');
end;

procedure TestUnsignedNarSize;
var
  Text, Err: string;
begin
  Text := NarInfoRender(StoreA, 'nar/max.nar', 'none', Sha256Empty,
    High(QWord), []);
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
  TestUnsignedNarSize;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    Halt(1);
  end;
  WriteLn('BAZAR_NARINFO_RENDER_SELFTEST_OK');
end.
