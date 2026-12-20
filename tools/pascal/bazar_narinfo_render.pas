{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Генерац╕я канон╕чного тексту narinfo для локального Bazar publisher.

  П╕дпису тут нема╓: майбутн╕й signer вставля╓ Signature п╕сля п╕дписаного
  преф╕кса StorePath/NarHash/NarSize/References. Transport metadata
  (URL/Compression/FileHash/FileSize) розташован╕ п╕сля References, як у
  реальних Guix narinfo, щоб ╖х можна було переписувати без зм╕ни п╕дпису.

  FileHash/FileSize описують байти файла за URL (можуть бути стисненими).
  NarHash/NarSize описують розпакований NAR. Для Compression=none пари
  зобов'язан╕ зб╕гатися.
}
unit bazar_narinfo_render;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Поверта╓ narinfo без Signature.
  StorePath: /gnu/store/<32 Nix-base32 chars>-<name> або /bazar/<╕м'я-верс╕я-7hex>
  Url:       в╕дносний шлях nar/...
  Compression: none, gzip, bzip2, lzip, xz або zstd
  FileSha256Hex/FileSize: SHA-256 та точний розм╕р transport-файла за URL.
  NarSha256Hex/NarSize: SHA-256 та точний розм╕р розпакованого NAR.
  References: basenames залежностей без /gnu/store/.
  Хибний або неоднозначний вх╕д да╓ порожн╕й рядок. }
function NarInfoRender(const StorePath, Url, Compression,
  FileSha256Hex, NarSha256Hex: string; FileSize, NarSize: QWord;
  const References: array of string): string;

implementation

uses
  Classes, SysUtils, bazar_narinfo;

const
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  StorePrefix = '/gnu/store/';
  BazarPrefix = '/bazar/';
  MaxFieldLength = 4096;
  MaxReferenceCount = 4096;
  NarInfoMaxBytes = 1024 * 1024;

function IsStoreNameChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-', '.', '_', '?', '='];
end;

function IsStoreBasename(const Value: string): Boolean;
var
  I: SizeInt;
begin
  Result := False;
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
  I: SizeInt;
begin
  Result := False;
  { Наше сховище: /bazar/<╕м'я-верс╕я-7hex>, без 32-символьного хеша Guix. }
  if Copy(Value, 1, Length(BazarPrefix)) = BazarPrefix then
  begin
    BaseName := Copy(Value, Length(BazarPrefix) + 1, MaxInt);
    if (BaseName = '') or (Length(BaseName) > MaxFieldLength) or (BaseName[1] = '.') then
      Exit;
    for I := 1 to Length(BaseName) do
      if not IsStoreNameChar(BaseName[I]) then
        Exit;
    Exit(True);
  end;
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
        if SegmentLength = 0 then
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
    (Value = 'bzip2') or (Value = 'lzip') or (Value = 'xz') or
    (Value = 'zstd');
end;

function NarInfoRender(const StorePath, Url, Compression,
  FileSha256Hex, NarSha256Hex: string; FileSize, NarSize: QWord;
  const References: array of string): string;
var
  I: LongInt;
  Refs, FileNix32, NarNix32: string;
  RefList: TStringList;
begin
  Result := '';
  if not IsStorePath(StorePath) then
    Exit;
  if not IsSafeNarUrl(Url) then
    Exit;
  if not IsSupportedCompression(Compression) then
    Exit;

  FileNix32 := NarInfoHashNixBase32(FileSha256Hex);
  NarNix32 := NarInfoHashNixBase32(NarSha256Hex);
  if (FileNix32 = '') or (NarNix32 = '') then
    Exit;

  if (Compression = 'none') and
     ((FileNix32 <> NarNix32) or (FileSize <> NarSize)) then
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

    { References are a set. Sort for deterministic output. }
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

  { Keep the signed fields first. A future signer inserts Signature here,
    before transport metadata, matching the Guix narinfo layout. }
  Result :=
    'StorePath: ' + StorePath + #10 +
    'NarHash: sha256:' + NarNix32 + #10 +
    'NarSize: ' + UIntToStr(NarSize) + #10 +
    'References: ' + Refs + #10 +
    'URL: ' + Url + #10 +
    'Compression: ' + Compression + #10 +
    'FileHash: sha256:' + FileNix32 + #10 +
    'FileSize: ' + UIntToStr(FileSize) + #10;

  if Length(Result) > NarInfoMaxBytes then
    Result := '';
end;

end.
