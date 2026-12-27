{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Порядок назв і значок запису для Командера (vy_fm).

  Винесено з vy_fm.pas за правилом 4 #3390: сортування за українською абеткою
  і вибір значка за розширенням — окрема відповідальність, без стану Командера.
  Тіла перенесено дослівно, поведінка та сама.
}
unit vy_fm_name;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_fm_fs;

{ Порядок назв за українською абеткою. }
function NameLess(const A, B: string): Boolean;
function LessEntry(const A, B: TEntry): Boolean;
{ Розширення з крапкою; без SysUtils. }
function DotExt(const Name: string): string;
function CommanderEntryIcon(const E: TEntry): LongInt;

implementation

uses
  vy_os, vy_text, vy_system_icons;

{ Вага літери в порядку назв: регістр не має важити, а ґ, є, і, ї стоять
  за українською абеткою (кодові точки кладуть їх після "я"). Літера а..я дає
  свій код, помножений на 4, вставні беруть місце одразу за сусідкою. }
function NameWeight(Cp: LongInt): LongInt;
begin
  if (Cp >= $41) and (Cp <= $5A) then
    Inc(Cp, $20)
  else if (Cp >= $0410) and (Cp <= $042F) then
    Inc(Cp, $20)
  else if (Cp >= $0400) and (Cp <= $040F) then
    Inc(Cp, $50)
  else if Cp = $0490 then
    Cp := $0491;
  case Cp of
    $0491: NameWeight := $0433 * 4 + 1;  { ґ після г }
    $0454: NameWeight := $0435 * 4 + 1;  { є після е }
    $0451: NameWeight := $0435 * 4 + 2;  { ё }
    $0456: NameWeight := $0438 * 4 + 1;  { і після и }
    $0457: NameWeight := $0438 * 4 + 2;  { ї після і }
  else
    NameWeight := Cp * 4;
  end;
end;

{ Апостроф (три написання) у порядку назв не важить, як у словнику. }
function NextLetter(const S: string; var P: LongInt; var Cp: LongInt): Boolean;
begin
  Cp := 0;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if (Cp <> $27) and (Cp <> $2019) and (Cp <> $02BC) then
      begin NextLetter := True; Exit; end;
  end;
  NextLetter := False;
end;

{ Порядок назв за абеткою, а не за байтами: порівнюємо ваги літер. }
function NameLess(const A, B: string): Boolean;
var
  Pa, Pb: LongInt;
  Ca, Cb: LongInt;
  Ha, Hb: Boolean;
begin
  Pa := 1;
  Pb := 1;
  repeat
    Ha := NextLetter(A, Pa, Ca);
    Hb := NextLetter(B, Pb, Cb);
    if not (Ha and Hb) then
      Break;
    Ca := NameWeight(Ca);
    Cb := NameWeight(Cb);
    if Ca <> Cb then
      begin NameLess := Ca < Cb; Exit; end;
  until False;
  { Спільний початок збігся: коротший іде першим. Літери однакові, а різняться
    лише апострофи чи регістр: порядок за байтами, щоб він був сталий. }
  if Ha <> Hb then
    begin NameLess := Hb; Exit; end;
  NameLess := A < B;
end;

function LessEntry(const A, B: TEntry): Boolean;
begin
  if A.IsDir <> B.IsDir then
    begin LessEntry := A.IsDir; Exit; end;
  LessEntry := NameLess(A.Name, B.Name);
end;

{ Розширення з крапкою; без SysUtils. }
function DotExt(const Name: string): string;
var
  I: LongInt;
begin
  for I := Length(Name) downto 1 do
    if Name[I] = '.' then
      begin DotExt := Copy(Name, I, Length(Name) - I + 1); Exit; end;
  DotExt := '';
end;

function IsImageExtension(const Ext: string): Boolean;
begin
  if (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or
     (Ext = '.gif') or (Ext = '.bmp') or (Ext = '.webp') then
  begin
    IsImageExtension := True;
    Exit;
  end;
  IsImageExtension := (Ext = '.svg') or (Ext = '.pbm') or
    (Ext = '.tif') or (Ext = '.tiff') or (Ext = '.ico') or
    (Ext = '.avif') or (Ext = '.heic');
end;

function IsAudioExtension(const Ext: string): Boolean;
begin
  if (Ext = '.wav') or (Ext = '.mp3') or (Ext = '.flac') or
     (Ext = '.ogg') or (Ext = '.opus') or (Ext = '.m4a') then
  begin
    IsAudioExtension := True;
    Exit;
  end;
  IsAudioExtension := (Ext = '.mid') or (Ext = '.aac') or
    (Ext = '.aif') or (Ext = '.aiff') or (Ext = '.wma') or
    (Ext = '.ape') or (Ext = '.amr');
end;

function IsVideoExtension(const Ext: string): Boolean;
begin
  if (Ext = '.mp4') or (Ext = '.mkv') or (Ext = '.webm') or
     (Ext = '.avi') or (Ext = '.mov') or (Ext = '.mpeg') then
  begin
    IsVideoExtension := True;
    Exit;
  end;
  IsVideoExtension := (Ext = '.mpg') or (Ext = '.m4v') or
    (Ext = '.3gp') or (Ext = '.3g2') or (Ext = '.wmv') or
    (Ext = '.flv');
end;

function IsArchiveExtension(const Ext: string): Boolean;
begin
  if (Ext = '.zip') or (Ext = '.tar') or (Ext = '.gz') or
     (Ext = '.xz') or (Ext = '.7z') or (Ext = '.rar') or
     (Ext = '.bz2') then
  begin
    IsArchiveExtension := True;
    Exit;
  end;
  if (Ext = '.zst') or (Ext = '.tgz') or (Ext = '.tbz') or
     (Ext = '.tbz2') or (Ext = '.txz') or (Ext = '.lz') or
     (Ext = '.lzma') then
  begin
    IsArchiveExtension := True;
    Exit;
  end;
  IsArchiveExtension := (Ext = '.lz4') or (Ext = '.br') or
    (Ext = '.deb') or (Ext = '.rpm') or (Ext = '.pkg') or
    (Ext = '.apk') or (Ext = '.appimage');
end;

function IsStorageExtension(const Ext: string): Boolean;
begin
  IsStorageExtension := (Ext = '.iso') or (Ext = '.img') or
    (Ext = '.dmg') or (Ext = '.vhd') or (Ext = '.vhdx') or
    (Ext = '.qcow2');
end;

function CommanderEntryIcon(const E: TEntry): LongInt;
var
  Ext: string;
begin
  if E.IsDir then
  begin
    if E.Name = '..' then
    begin
      CommanderEntryIcon := SystemIconBack;
      Exit;
    end;
    CommanderEntryIcon := SystemIconFolder;
    Exit;
  end;
  Ext := OsLowerCase(DotExt(E.Name));
  if IsImageExtension(Ext) then
  begin
    CommanderEntryIcon := SystemIconImage;
    Exit;
  end;
  if IsAudioExtension(Ext) then
  begin
    CommanderEntryIcon := SystemIconAudio;
    Exit;
  end;
  if IsVideoExtension(Ext) then
  begin
    CommanderEntryIcon := SystemIconVideo;
    Exit;
  end;
  if IsArchiveExtension(Ext) then
  begin
    CommanderEntryIcon := SystemIconArchive;
    Exit;
  end;
  if IsStorageExtension(Ext) then
  begin
    CommanderEntryIcon := SystemIconStorage;
    Exit;
  end;
  CommanderEntryIcon := SystemIconDocument;
end;

end.
  if E.IsDir then
  begin
    if E.Name = '..' then
      begin CommanderEntryIcon := SystemIconBack; Exit; end;
    CommanderEntryIcon := SystemIconFolder; Exit;
  end;
  Ext := OsLowerCase(DotExt(E.Name));
  if (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or
     (Ext = '.gif') or (Ext = '.bmp') or (Ext = '.webp') or
     (Ext = '.svg') or (Ext = '.pbm') or (Ext = '.tif') or
     (Ext = '.tiff') or (Ext = '.ico') or (Ext = '.avif') or
     (Ext = '.heic') then
    begin CommanderEntryIcon := SystemIconImage; Exit; end;
  if (Ext = '.wav') or (Ext = '.mp3') or (Ext = '.flac') or
     (Ext = '.ogg') or (Ext = '.opus') or (Ext = '.m4a') or
     (Ext = '.mid') or (Ext = '.aac') or (Ext = '.aif') or
     (Ext = '.aiff') or (Ext = '.wma') or (Ext = '.ape') or
     (Ext = '.amr') then
    begin CommanderEntryIcon := SystemIconAudio; Exit; end;
  if (Ext = '.mp4') or (Ext = '.mkv') or (Ext = '.webm') or
     (Ext = '.avi') or (Ext = '.mov') or (Ext = '.mpeg') or
     (Ext = '.mpg') or (Ext = '.m4v') or (Ext = '.3gp') or
     (Ext = '.3g2') or (Ext = '.wmv') or (Ext = '.flv') then
    begin CommanderEntryIcon := SystemIconVideo; Exit; end;
  if (Ext = '.zip') or (Ext = '.tar') or (Ext = '.gz') or
     (Ext = '.xz') or (Ext = '.7z') or (Ext = '.rar') or
     (Ext = '.bz2') or (Ext = '.zst') or (Ext = '.tgz') or
     (Ext = '.tbz') or (Ext = '.tbz2') or (Ext = '.txz') or
     (Ext = '.lz') or (Ext = '.lzma') or (Ext = '.lz4') or
     (Ext = '.br') or (Ext = '.deb') or (Ext = '.rpm') or
     (Ext = '.pkg') or (Ext = '.apk') or (Ext = '.appimage') then
    begin CommanderEntryIcon := SystemIconArchive; Exit; end;
  if (Ext = '.iso') or (Ext = '.img') or (Ext = '.dmg') or
     (Ext = '.vhd') or (Ext = '.vhdx') or (Ext = '.qcow2') then
    begin CommanderEntryIcon := SystemIconStorage; Exit; end;
  CommanderEntryIcon := SystemIconDocument;
end;

end.
