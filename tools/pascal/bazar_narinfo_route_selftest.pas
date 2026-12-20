{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест маршрутизац╕╖ кеша зам╕нник╕в. Головне - щоб жоден шлях не
  виводив за меж╕ CacheRoot. }
program bazar_narinfo_route_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check(FilePath = WantFile, What + ': файл ' + FilePath + ' зам╕сть ' + WantFile);
end;

procedure ExpectReject(const Path, What: string);
var
  FilePath, Err: string;
begin
  Check(not NarInfoRoute(Path, Root, FilePath, Err), What + ': мусило бути в╕дхилене');
  Check(Err <> '', What + ': причина непорожня');
  Check(FilePath = '', What + ': шлях не вигаданий');
end;

begin
  ExpectOk('/nix-cache-info', Root + '/nix-cache-info', 'nix-cache-info');
  ExpectOk('/' + GoodHash + '.narinfo', Root + '/' + GoodHash + '.narinfo',
    'звичайний narinfo');
  ExpectOk('/nar/abc.nar.zst', Root + '/nar/abc.nar.zst', 'арх╕в');

  ExpectReject('', 'порожн╕й шлях');
  ExpectReject('nix-cache-info', 'без пров╕дного слеша');
  ExpectReject('/../etc/passwd', 'вих╕д угору');
  ExpectReject('/nar/../../etc/passwd', 'вих╕д угору через nar');
  ExpectReject('/a//b', 'подв╕йний слеш');
  ExpectReject('/short.narinfo', 'короткий хеш');
  ExpectReject('/' + Copy(GoodHash, 1, 31) + 'X.narinfo', 'хибний символ у хеш╕');
  ExpectReject('/nar/', 'порожн╓ ╕м''я арх╕ву');
  ExpectReject('/nar/a/b.nar', 'слеш в ╕мен╕ арх╕ву');
  ExpectReject('/other/thing', 'нев╕домий шлях');

  { Порожн╕й кор╕нь кеша - теж в╕дмова, а не шлях в╕д кореня системи. }
  Check(not NarInfoRoute('/nix-cache-info', '', FilePath, Err),
    'порожн╕й кор╕нь в╕дхиля╓ться');

  if Failures > 0 then
  begin
    WriteLn(Format('збо╖в: %d', [Failures]));
    Halt(1);
  end;
  WriteLn('BAZAR_NARINFO_ROUTE_SELFTEST_OK');
end.
