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
