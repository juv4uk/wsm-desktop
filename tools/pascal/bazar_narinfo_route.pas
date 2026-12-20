{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Куди в╕ддавати запит кеша зам╕нник╕в. Це чиста частина майбутнього
  сервера narinfo: сокет╕в не торка╓ться, тому ╖╖ можна перев╕рити.

  Нав╕що окремо: guix publish - це HTTP-сервер, ╕ щоб прибрати гу╕кс-джобу,
  Базаров╕ потр╕бна та сама в╕ддача. Маршрутизац╕я - перше м╕сце, де
  помиляються: '../../etc/passwd' не ма╓ стати шляхом у кеш╕.

  Правила навмисно вузьк╕: усе, що не ╓ <hash>.narinfo, nar/<name> або
  nix-cache-info, в╕дхиля╓ться. Краще 404, н╕ж в╕ддати чужий файл.
}
unit bazar_narinfo_route;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  { Довжина хеша в ╕мен╕ narinfo: Nix base32 в╕д SHA-256. }
  NarInfoHashLen = 32;
  NarInfoAlphabet = '0123456789abcdfghijklmnpqrsvwxyz';

{ В╕добража╓ шлях запиту у файл п╕д CacheRoot.
  RequestPath - як прийшло, з пров╕дним '/'.
  FilePath    - куди читати, якщо Result = True.
  ErrorText   - причина в╕дмови, якщо Result = False. }
function NarInfoRoute(const RequestPath, CacheRoot: string;
  out FilePath, ErrorText: string): Boolean;

implementation

uses
  SysUtils;

function IsNarInfoHash(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(S) <> NarInfoHashLen then
    Exit;
  for I := 1 to Length(S) do
    if Pos(S[I], NarInfoAlphabet) = 0 then
      Exit;
  Result := True;
end;

{ ╤м'я файла арх╕ву: без слеш╕в, без '..', без керуючих символ╕в. }
function IsSafeArchiveName(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (S = '') or (Length(S) > 200) then
    Exit;
  if Pos('..', S) > 0 then
    Exit;
  for I := 1 to Length(S) do
    if (S[I] = '/') or (S[I] = '\') or (Ord(S[I]) < 32) then
      Exit;
  Result := True;
end;

function NarInfoRoute(const RequestPath, CacheRoot: string;
  out FilePath, ErrorText: string): Boolean;
var
  Rest, Hash, Name: string;
begin
  Result := False;
  FilePath := '';
  ErrorText := '';

  if CacheRoot = '' then
  begin
    ErrorText := 'кор╕нь кеша не заданий';
    Exit;
  end;
  if (RequestPath = '') or (RequestPath[1] <> '/') then
  begin
    ErrorText := 'шлях запиту ма╓ починатися з /';
    Exit;
  end;
  { Подв╕йний слеш ╕ '..' - спроба вийти за меж╕ кеша або зб╕й у
    кл╕╓нт╕; ╕ те, й те в╕дхиля╓мо. }
  if (Pos('..', RequestPath) > 0) or (Pos('//', RequestPath) > 0) then
  begin
    ErrorText := 'шлях м╕стить .. або //';
    Exit;
  end;

  Rest := Copy(RequestPath, 2, Length(RequestPath) - 1);

  if Rest = 'nix-cache-info' then
  begin
    FilePath := CacheRoot + '/nix-cache-info';
    Result := True;
    Exit;
  end;

  if (Length(Rest) > 8) and (Copy(Rest, Length(Rest) - 7, 8) = '.narinfo') then
  begin
    Hash := Copy(Rest, 1, Length(Rest) - 8);
    if not IsNarInfoHash(Hash) then
    begin
      ErrorText := '╕м''я narinfo ма╓ бути 32 символи nix-base32';
      Exit;
    end;
    FilePath := CacheRoot + '/' + Rest;
    Result := True;
    Exit;
  end;

  if Copy(Rest, 1, 4) = 'nar/' then
  begin
    Name := Copy(Rest, 5, Length(Rest) - 4);
    if not IsSafeArchiveName(Name) then
    begin
      ErrorText := 'неприпустиме ╕м''я арх╕ву';
      Exit;
    end;
    FilePath := CacheRoot + '/nar/' + Name;
    Result := True;
    Exit;
  end;

  ErrorText := 'нев╕домий шлях кеша';
end;

end.
