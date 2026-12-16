{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Перевірка локального narinfo проти NAR-архіву.
  Перевіряються NarHash (SHA-256 у Nix/Guix base32) та NarSize.
  Цей модуль не завантажує metadata і не автентифікує Signature.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit bazar_narinfo;

interface

{ Nix/Guix base32 з 64 hex-символів SHA-256. Порожній рядок для хибного hex. }
function NarInfoHashNixBase32(const Sha256Hex: string): string;

{ NarInfoText — байти локального narinfo. ArchiveSha256Hex — SHA-256 NAR-файла,
  ArchiveSize — його точний розмір у байтах. }
function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;
var
  I: LongInt;
  Refs: string;
begin
  Result := '';
  if (StorePath = '') or (Url = '') or (Compression = '') then
    Exit;
  if NarInfoHashNixBase32(Sha256Hex) = '' then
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
    'NarHash: sha256:' + NarInfoHashNixBase32(Sha256Hex) + #10 +
    'NarSize: ' + IntToStr(NarSize) + #10 +
    'References: ' + Refs + #10;
end;

function NarInfoMatches(const NarInfoText, ArchiveSha256Hex: string;
  ArchiveSize: QWord; out ErrorText: string): Boolean;


{ Будує текст narinfo без рядка Signature. Підпис додає той, хто володіє
  приватним ключем: цей модуль приватних ключів не читає (див.
  bazar_guix_signature), тож мовчки вдавати підпис він не має права.

  StorePath — повний шлях у сховищі; Url — відносний шлях архіву;
  Compression — 'zstd', 'xz' або 'none'; Sha256Hex — SHA-256 NAR-файла
  (64 hex-символи); NarSize — його точний розмір; References — базові
  імена залежностей (без каталогу сховища). }
function NarInfoRender(const StorePath, Url, Compression, Sha256Hex: string;
  NarSize: QWord; const References: array of string): string;

{ Читає локальний narinfo (не symlink, максимум 1 MiB) і перевіряє архівні
  hash/size, уже обчислені з відкритого NAR-потоку. }
function VerifyNarInfoFile(const NarInfoPath, ArchiveSha256Hex: string;
  ArchiveSize: QWord; out ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar;

const
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  NarInfoMaxBytes = 1024 * 1024;

function HexNibble(C: Char): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function NarInfoHashNixBase32(const Sha256Hex: string): string;
var
  Bytes: array[0..31] of Byte;
  I, N, BitPos, BytePos, Shift, Digit, HiNibble, LoNibble: Integer;
begin
  Result := '';
  if Length(Sha256Hex) <> 64 then
    Exit;
  for I := 0 to 31 do
  begin
    HiNibble := HexNibble(Sha256Hex[I * 2 + 1]);
    LoNibble := HexNibble(Sha256Hex[I * 2 + 2]);
    if (HiNibble < 0) or (LoNibble < 0) then
      Exit;
    Bytes[I] := Byte((HiNibble shl 4) or LoNibble);
  end;

  { Nix32 emits the highest 5-bit group first but reads bytes from the end. }
  for N := 51 downto 0 do
  begin
    BitPos := N * 5;
    BytePos := BitPos div 8;
    Shift := BitPos mod 8;
    Digit := Bytes[BytePos] shr Shift;
    if (Shift <> 0) and (BytePos + 1 < 32) then
      Digit := Digit or (Bytes[BytePos + 1] shl (8 - Shift));
    Result := Result + Nix32Alphabet[(Digit and 31) + 1];
  end;
end;

function ParseNarSize(const S: string; out Value: QWord): Boolean;
var
  I, Digit: Integer;
begin
  Result := False;
  Value := 0;
  if (S = '') or (Length(S) > 20) then
    Exit;
  if (Length(S) > 1) and (S[1] = '0') then
    Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then
      Exit;
    Digit := Ord(S[I]) - Ord('0');
    if Value > (High(QWord) - QWord(Digit)) div 10 then
      Exit;
    Value := Value * 10 + QWord(Digit);
  end;
  Result := True;
end;

function ParseNarInfo(const Text: string; out HashValue: string;
  out SizeValue: QWord; out ErrorText: string): Boolean;
var
  StartAt, LineEnd, Colon, I: SizeInt;
  Line, Key, Value: string;
  HashSeen, SizeSeen: Boolean;
begin
  Result := False;
  HashValue := '';
  SizeValue := 0;
  ErrorText := '';
  HashSeen := False;
  SizeSeen := False;

  if (Text = '') or (Length(Text) > NarInfoMaxBytes) then
  begin
    ErrorText := 'narinfo має бути непорожнім і не більшим за 1 MiB';
    Exit;
  end;

  StartAt := 1;
  while StartAt <= Length(Text) + 1 do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);

    if (Line <> '') then
    begin
      for I := 1 to Length(Line) do
        if (Line[I] < ' ') and (Line[I] <> #9) then
        begin
          ErrorText := 'narinfo містить керівний символ у рядку';
          Exit;
        end;

      Colon := Pos(':', Line);
      if (Colon < 2) or (Colon >= Length(Line)) or
         (Line[Colon + 1] <> ' ') then
      begin
        ErrorText := 'порушено формат narinfo: очікується «ключ: значення»';
        Exit;
      end;
      Key := Copy(Line, 1, Colon - 1);
      Value := Copy(Line, Colon + 2, Length(Line) - Colon - 1);
      for I := 1 to Length(Key) do
        if not (Key[I] in ['A'..'Z', 'a'..'z', '0'..'9', '-']) then
        begin
          ErrorText := 'narinfo містить недопустиме ім’я поля';
          Exit;
        end;

      if Key = 'NarHash' then
      begin
        if HashSeen then
        begin
          ErrorText := 'narinfo містить повторне поле NarHash';
          Exit;
        end;
        HashSeen := True;
        HashValue := Value;
      end
      else if Key = 'NarSize' then
      begin
        if SizeSeen then
        begin
          ErrorText := 'narinfo містить повторне поле NarSize';
          Exit;
        end;
        SizeSeen := True;
        if not ParseNarSize(Value, SizeValue) then
        begin
          ErrorText := 'NarSize має бути канонічним десятковим числом без переповнення';
          Exit;
        end;
      end;
    end;

    if LineEnd > Length(Text) then
      Break;
    StartAt := LineEnd + 1;
  end;

  if not HashSeen then
  begin
    ErrorText := 'narinfo не містить NarHash';
    Exit;
  end;
  if not SizeSeen then
  begin
    ErrorText := 'narinfo не містить NarSize';
    Exit;
  end;
  if Copy(HashValue, 1, 7) <> 'sha256:' then
  begin
    ErrorText := 'NarHash має використовувати sha256:Nix-base32';
    Exit;
  end;
  if Length(HashValue) <> 7 + 52 then
  begin
    ErrorText := 'NarHash SHA-256 Nix-base32 має містити рівно 52 символи';
    Exit;
  end;
  for I := 8 to Length(HashValue) do
    if Pos(Copy(HashValue, I, 1), Nix32Alphabet) = 0 then
    begin
      ErrorText := 'NarHash містить символ поза алфавітом Nix-base32';
      Exit;
    end;
  Result := True;
end;

function NarInfoMatches(const NarInfoText, ArchiveSha256Hex: string;
  ArchiveSize: QWord; out ErrorText: string): Boolean;
var
  NarHash, ExpectedHash: string;
  NarSize: QWord;
begin
  Result := False;
  ErrorText := '';
  if NarInfoHashNixBase32(ArchiveSha256Hex) = '' then
  begin
    ErrorText := 'SHA-256 архіву має бути рівно 64 hex-символи';
    Exit;
  end;
  if not ParseNarInfo(NarInfoText, NarHash, NarSize, ErrorText) then
    Exit;

  ExpectedHash := 'sha256:' + NarInfoHashNixBase32(ArchiveSha256Hex);
  if NarHash <> ExpectedHash then
  begin
    ErrorText := 'NarHash у narinfo не збігається з SHA-256 архіву';
    Exit;
  end;
  if NarSize <> ArchiveSize then
  begin
    ErrorText := 'NarSize у narinfo не збігається з розміром архіву';
    Exit;
  end;
  Result := True;
end;

function VerifyNarInfoFile(const NarInfoPath, ArchiveSha256Hex: string;
  ArchiveSize: QWord; out ErrorText: string): Boolean;
var
  F: TFileStream;
  Text: string;
begin
  Result := False;
  ErrorText := '';
  if (NarInfoPath = '') or not IsRegularFile(NarInfoPath) then
  begin
    ErrorText := 'narinfo не знайдено або це не звичайний файл: ' + NarInfoPath;
    Exit;
  end;
  try
    F := TFileStream.Create(NarInfoPath, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > NarInfoMaxBytes) then
      begin
        ErrorText := 'розмір narinfo має бути в межах 1..1 MiB';
        Exit;
      end;
      SetLength(Text, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати narinfo: ' + E.Message;
      Exit;
    end;
  end;
  Result := NarInfoMatches(Text, ArchiveSha256Hex, ArchiveSize, ErrorText);
end;

end.