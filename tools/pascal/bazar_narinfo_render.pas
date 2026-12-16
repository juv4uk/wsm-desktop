{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Генерація тексту narinfo. Окремий юніт, а не правка bazar_narinfo:
  той займається розбором і перевіркою, і чіпати його заради
  генерування означало б ризикувати робочим кодом.

  Підпису тут немає навмисно. Guix підписує ECDSA над Ed25519 через
  libgcrypt, а bazar_guix_signature за своїм контрактом приватних
  ключів не читає. Мовчки вдавати підпис цей юніт не має права.
}
unit bazar_narinfo_render;

{$mode objfpc}{$H+}

interface

{ Текст narinfo без рядка Signature.
    StorePath   — повний шлях у сховищі, наприклад /gnu/store/…-x
    Url         — відносний шлях архіву, наприклад nar/abc.nar.zst
    Compression — 'zstd', 'xz' або 'none'
    Sha256Hex   — SHA-256 NAR-файла, рівно 64 hex-символи
    NarSize     — точний розмір NAR-файла
    References  — базові імена залежностей без каталогу сховища

  Порожній рядок, якщо вхід непридатний: краще нічого, ніж кривий
  narinfo, який Guix мовчки не прийме. }
function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;

implementation

uses
  SysUtils, bazar_narinfo;

function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;
var
  I: LongInt;
  Refs, Nix32: string;
begin
  Result := '';
  if (StorePath = '') or (Url = '') or (Compression = '') then
    Exit;
  Nix32 := NarInfoHashNixBase32(Sha256Hex);
  if Nix32 = '' then
    Exit;

  Refs := '';
  for I := 0 to High(References) do
    if References[I] <> '' then
    begin
      if Refs <> '' then
        Refs := Refs + ' ';
      Refs := Refs + References[I];
    end;

  Result :=
    'StorePath: ' + StorePath + #10 +
    'URL: ' + Url + #10 +
    'Compression: ' + Compression + #10 +
    'NarHash: sha256:' + Nix32 + #10 +
    'NarSize: ' + IntToStr(NarSize) + #10 +
    'References: ' + Refs + #10;
end;

end.
