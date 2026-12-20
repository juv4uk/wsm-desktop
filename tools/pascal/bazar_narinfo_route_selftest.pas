{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест маршрутизації кеша замінників. Головне - щоб жоден шлях не
  виводив за межі CacheRoot. }
program bazar_narinfo_route_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  SysUtils, bazar_narinfo_route;

const
  Root = '/srv/cache';
  GoodHash = '0123456789abcdfghijklmnpqrsvwxyz';

var
  Failures: LongInt = 0;
  FilePath, Err: string;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure ExpectOk(const Path, WantFile, What: string);
var
  FilePath, Err: string;
begin
  Check(NarInfoRoute(Path, Root, FilePath, Err), What + ': прийнято (' + Err + ')');
  Check(FilePath = WantFile, What + ': файл ' + FilePath + ' замість ' + WantFile);
end;

procedure ExpectReject(const Path, What: string);
var
  FilePath, Err: string;
begin
  Check(not NarInfoRoute(Path, Root, FilePath, Err), What + ': мусило бути відхилене');
  Check(Err <> '', What + ': причина непорожня');
  Check(FilePath = '', What + ': шлях не вигаданий');
end;

begin
  ExpectOk('/nix-cache-info', Root + '/nix-cache-info', 'nix-cache-info');
  ExpectOk('/' + GoodHash + '.narinfo', Root + '/' + GoodHash + '.narinfo',
    'звичайний narinfo');
  ExpectOk('/nar/abc.nar.zst', Root + '/nar/abc.nar.zst', 'архів');

  ExpectReject('', 'порожній шлях');
  ExpectReject('nix-cache-info', 'без провідного слеша');
  ExpectReject('/../etc/passwd', 'вихід угору');
  ExpectReject('/nar/../../etc/passwd', 'вихід угору через nar');
  ExpectReject('/a//b', 'подвійний слеш');
  ExpectReject('/short.narinfo', 'короткий хеш');
  ExpectReject('/' + Copy(GoodHash, 1, 31) + 'X.narinfo', 'хибний символ у хеші');
  ExpectReject('/nar/', 'порожнє ім''я архіву');
  ExpectReject('/nar/a/b.nar', 'слеш в імені архіву');
  ExpectReject('/other/thing', 'невідомий шлях');

  { Порожній корінь кеша - теж відмова, а не шлях від кореня системи. }
  Check(not NarInfoRoute('/nix-cache-info', '', FilePath, Err),
    'порожній корінь відхиляється');

  if Failures > 0 then
  begin
    WriteLn(Format('збоїв: %d', [Failures]));
    Halt(1);
  end;
  WriteLn('BAZAR_NARINFO_ROUTE_SELFTEST_OK');
end.
