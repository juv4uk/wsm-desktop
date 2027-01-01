{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Куди віддавати запит кеша замінників. Це чиста частина майбутнього
  сервера narinfo: сокетів не торкається, тому її можна перевірити.

  Навіщо окремо: guix publish - це HTTP-сервер, і щоб прибрати гуікс-джобу,
  Базарові потрібна та сама віддача. Маршрутизація - перше місце, де
  помиляються: '../../etc/passwd' не має стати шляхом у кеші.

  Правила навмисно вузькі: усе, що не є <hash>.narinfo, nar/<name> або
  nix-cache-info, відхиляється. Краще 404, ніж віддати чужий файл.
}
unit bazar_narinfo_route;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  { Довжина хеша в імені narinfo: Nix base32 від SHA-256. }
  NarInfoHashLen = 32;
  NarInfoAlphabet = '0123456789abcdfghijklmnpqrsvwxyz';

{ Відображає шлях запиту у файл під CacheRoot.
  RequestPath - як прийшло, з провідним '/'.
  FilePath    - куди читати, якщо Result = True.
  ErrorText   - причина відмови, якщо Result = False. }
function NarInfoRoute(const RequestPath, CacheRoot: string;
  var FilePath, ErrorText: string): Boolean;

implementation

uses
  SysUtils;

function IsNarInfoHash(const S: string): Boolean;
var
  I: LongInt;
begin
  IsNarInfoHash := False;
  if Length(S) <> NarInfoHashLen then
    Exit;
  for I := 1 to Length(S) do
    if Pos(S[I], NarInfoAlphabet) = 0 then
      Exit;
  IsNarInfoHash := True;
end;

{ Ім'я файла архіву: без слешів, без '..', без керуючих символів. }
function IsSafeArchiveName(const S: string): Boolean;
var
  I: LongInt;
begin
  IsSafeArchiveName := False;
  if (S = '') or (Length(S) > 200) then
    Exit;
  if Pos('..', S) > 0 then
    Exit;
  for I := 1 to Length(S) do
    if (S[I] = '/') or (S[I] = '\') or (Ord(S[I]) < 32) then
      Exit;
  IsSafeArchiveName := True;
end;

function NarInfoRoute(const RequestPath, CacheRoot: string;
  var FilePath, ErrorText: string): Boolean;
var
  Rest, Hash, Name: string;
begin
  NarInfoRoute := False;
  FilePath := '';
  ErrorText := '';

  if CacheRoot = '' then
  begin
    ErrorText := 'корінь кеша не заданий';
    Exit;
  end;
  if (RequestPath = '') or (RequestPath[1] <> '/') then
  begin
    ErrorText := 'шлях запиту має починатися з /';
    Exit;
  end;
  { Подвійний слеш і '..' - спроба вийти за межі кеша або збій у
    клієнті; і те, й те відхиляємо. }
  if (Pos('..', RequestPath) > 0) or (Pos('//', RequestPath) > 0) then
  begin
    ErrorText := 'шлях містить .. або //';
    Exit;
  end;

  Rest := Copy(RequestPath, 2, Length(RequestPath) - 1);

  if Rest = 'nix-cache-info' then
  begin
    FilePath := CacheRoot + '/nix-cache-info';
    NarInfoRoute := True;
    Exit;
  end;

  if (Length(Rest) > 8) and (Copy(Rest, Length(Rest) - 7, 8) = '.narinfo') then
  begin
    Hash := Copy(Rest, 1, Length(Rest) - 8);
    if not IsNarInfoHash(Hash) then
    begin
      ErrorText := 'ім''я narinfo має бути 32 символи nix-base32';
      Exit;
    end;
    FilePath := CacheRoot + '/' + Rest;
    NarInfoRoute := True;
    Exit;
  end;

  if Copy(Rest, 1, 4) = 'nar/' then
  begin
    Name := Copy(Rest, 5, Length(Rest) - 4);
    if not IsSafeArchiveName(Name) then
    begin
      ErrorText := 'неприпустиме ім''я архіву';
      Exit;
    end;
    FilePath := CacheRoot + '/nar/' + Name;
    NarInfoRoute := True;
    Exit;
  end;

  ErrorText := 'невідомий шлях кеша';
end;

end.
