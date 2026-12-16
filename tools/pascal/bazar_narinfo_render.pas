{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Генерація канонічного тексту narinfo для локального Bazar publisher.

  Це окремий юніт: bazar_narinfo відповідає за читання/перевірку.
  Генератор не підписує метадані й ніколи не додає Signature.

  Усі поля приходять із межі публікатора, тому перед конкатенацією
  перевіряємо store path, відносний URL, алгоритм компресії та кожне
  посилання. Забороняємо CR/LF injection і неоднозначні шляхи.
}
unit bazar_narinfo_render;

{$mode objfpc}{$H+}

interface

{ Повертає канонічний narinfo без Signature.
  StorePath: /gnu/store/<32 Nix-base32 chars>-<name>
  Url:       відносний шлях nar/...
  Compression: none, gzip, bzip2, xz або zstd
  Sha256Hex: SHA-256 NAR bytes, 64 hex-символи
  References: basename store paths (без /gnu/store/).
  Хибний або неоднозначний вхід дає порожній рядок. }
function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;

implementation

uses
  Classes, SysUtils, bazar_narinfo;

const
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  StorePrefix = '/gnu/store/';
  MaxFieldLength = 4096;
  MaxReferenceCount = 4096;

function IsStoreNameChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.', '_', '?', '='];
end;

function IsStoreBasename(const Value: string): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  { Nix/Guix store basename: 32-character Nix base32 hash, '-', nonempty name. }
  if (Length(Value) < 34) or (Length(Value) > MaxFieldLength) then
    Exit;
  for I := 1 to 32 do
    if Pos(Value[I], Nix32Alphabet) = 0 then
      Exit;
  if Value[33] <> '-' then
    Exit;
  for I := 34 to Length(Value) do
    if not IsStoreNameChar(Value[I]) then
      Exit;
  Result := True;
end;

function IsStorePath(const Value: string): Boolean;
var
  BaseName: string;
begin
  Result := False;
  if (Length(Value) <= Length(StorePrefix)) or
     (Copy(Value, 1, Length(StorePrefix)) <> StorePrefix) then
    Exit;
  BaseName := Copy(Value, Length(StorePrefix) + 1, MaxInt);
  if Pos('/', BaseName) <> 0 then
    Exit;
  Result := IsStoreBasename(BaseName);
end;

function IsSafeNarUrl(const Value: string): Boolean;
var
  I, SegmentStart, SegmentLength: SizeInt;
  C: Char;
begin
  Result := False;
  if (Length(Value) <= 4) or (Length(Value) > MaxFieldLength) then
    Exit;
  if Copy(Value, 1, 4) <> 'nar/' then
    Exit;

  SegmentStart := 5;
  for I := 5 to Length(Value) + 1 do
  begin
    if I <= Length(Value) then
    begin
      C := Value[I];
      if C = '/' then
      begin
        SegmentLength := I - SegmentStart;
        if (SegmentLength = 0) then
          Exit;
        if (Copy(Value, SegmentStart, SegmentLength) = '.') or
           (Copy(Value, SegmentStart, SegmentLength) = '..') then
          Exit;
        SegmentStart := I + 1;
        Continue;
      end;
      if not (C in ['A'..'Z', 'a'..'z', '0'..'9', '.', '_', '-', '+', '~']) then
        Exit;
    end
    else
    begin
      SegmentLength := I - SegmentStart;
      if (SegmentLength = 0) or
         (Copy(Value, SegmentStart, SegmentLength) = '.') or
         (Copy(Value, SegmentStart, SegmentLength) = '..') then
        Exit;
    end;
  end;
  Result := True;
end;

function IsSupportedCompression(const Value: string): Boolean;
begin
  Result := (Value = 'none') or (Value = 'gzip') or
    (Value = 'bzip2') or (Value = 'xz') or (Value = 'zstd');
end;

function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;
var
  I: LongInt;
  Refs, Nix32: string;
  RefList: TStringList;
begin
  Result := '';
  if not IsStorePath(StorePath) then
    Exit;
  if not IsSafeNarUrl(Url) then
    Exit;
  if not IsSupportedCompression(Compression) then
    Exit;
  if (Length(Sha256Hex) <> 64) or (Length(StorePath) > MaxFieldLength) then
    Exit;

  Nix32 := NarInfoHashNixBase32(Sha256Hex);
  if Nix32 = '' then
    Exit;

  if Length(References) > MaxReferenceCount then
    Exit;

  RefList := TStringList.Create;
  try
    RefList.CaseSensitive := True;
    for I := 0 to High(References) do
    begin
      if not IsStoreBasename(References[I]) then
        Exit;
      if RefList.IndexOf(References[I]) >= 0 then
        Exit;
      RefList.Add(References[I]);
    end;

    { References are a set. Sort to make output independent of caller order. }
    RefList.Sort;
    Refs := '';
    for I := 0 to RefList.Count - 1 do
    begin
      if I > 0 then
        Refs := Refs + ' ';
      Refs := Refs + RefList[I];
    end;
  finally
    RefList.Free;
  end;

  Result :=
    'StorePath: ' + StorePath + #10 +
    'URL: ' + Url + #10 +
    'Compression: ' + Compression + #10 +
    'NarHash: sha256:' + Nix32 + #10 +
    'NarSize: ' + UIntToStr(NarSize) + #10 +
    'References: ' + Refs + #10;

  if Length(Result) > 1024 * 1024 then
    Result := '';
end;

end.
