{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест NarInfoRender: згенерований narinfo мусить читатися наявним
  розбирачем і звірятися з архівом. Якщо генератор і розбирач
  розійдуться, Guix мовчки не знайде замінника. }
program bazar_narinfo_render_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, bazar_narinfo, bazar_narinfo_render;

const
  Sha256Empty = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855';
  Sha256Abc   = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

var
  Failures: LongInt = 0;

procedure Check(const Cond: Boolean; const What: string);
begin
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
  Text := NarInfoRender('/gnu/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-x',
    'nar/abc.nar.zst', 'zstd', Sha256Empty, 1234,
    ['bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-y']);
  Check(Text <> '', 'рендер не порожній');
  Check(NarInfoMatches(Text, Sha256Empty, 1234, Err),
    'власний narinfo звіряється: ' + Err);
end;

procedure TestFields;
var
  Text: string;
begin
  Text := NarInfoRender('/gnu/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-x',
    'nar/abc.nar.zst', 'zstd', Sha256Empty, 1234, ['b-y', 'c-z']);
  Check(Pos('StorePath: /gnu/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-x', Text) = 1,
    'StorePath першим рядком');
  Check(Pos('URL: nar/abc.nar.zst', Text) > 0, 'URL на місці');
  Check(Pos('Compression: zstd', Text) > 0, 'Compression на місці');
  Check(Pos('NarSize: 1234', Text) > 0, 'NarSize на місці');
  Check(Pos('References: b-y c-z', Text) > 0, 'References через пробіл');
  Check(Pos('Signature:', Text) = 0, 'без рядка Signature');
end;

procedure TestRejectsBadInput;
begin
  Check(NarInfoRender('', 'u', 'zstd', Sha256Empty, 1, []) = '',
    'без StorePath відмова');
  Check(NarInfoRender('/gnu/store/x', '', 'zstd', Sha256Empty, 1, []) = '',
    'без URL відмова');
  Check(NarInfoRender('/gnu/store/x', 'u', '', Sha256Empty, 1, []) = '',
    'без Compression відмова');
  Check(NarInfoRender('/gnu/store/x', 'u', 'zstd', 'abc', 1, []) = '',
    'хибний хеш відмова');
  Check(NarInfoRender('/gnu/store/x', 'u', 'zstd', '', 1, []) = '',
    'порожній хеш відмова');
end;

procedure TestEmptyReferences;
var
  Text, Err: string;
begin
  Text := NarInfoRender('/gnu/store/x', 'u', 'none', Sha256Abc, 0, []);
  Check(Text <> '', 'без references теж рендериться');
  Check(NarInfoMatches(Text, Sha256Abc, 0, Err),
    'порожні references звіряються: ' + Err);
end;

procedure TestMismatchRejected;
var
  Text, Err: string;
begin
  Text := NarInfoRender('/gnu/store/x', 'u', 'none', Sha256Empty, 100, []);
  Check(not NarInfoMatches(Text, Sha256Empty, 101, Err), 'інший розмір відхиляється');
  Check(not NarInfoMatches(Text, Sha256Abc, 100, Err), 'інший хеш відхиляється');
end;

begin
  TestRoundTrip;
  TestFields;
  TestRejectsBadInput;
  TestEmptyReferences;
  TestMismatchRejected;
  if Failures > 0 then
  begin
    WriteLn(Format('збоїв: %d', [Failures]));
    Halt(1);
  end;
  WriteLn('BAZAR_NARINFO_RENDER_SELFTEST_OK');
end.
