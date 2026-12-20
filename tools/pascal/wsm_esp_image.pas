{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  ESP в образ╕ (#1653, зр╕з 2): знаходить у GPT-образ╕ ╓диний розд╕л ESP, формату╓ його
  як FAT32, кладе файли й одразу чита╓ назад: SHA-256 кожного файла ма╓ зб╕гтися з
  вих╕дним. Працю╓ лише з╕ звичайним файлом-образом, який щойно створив
  wsm_gpt_image (шлях перев╕ря╓ться так само, як там: пристро╖ в╕дхиляються).
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

unit wsm_esp_image;

interface

uses
  SysUtils, Classes, wsm_gpt_image, wsm_fat32;

{ ╤дентиф╕катор тому FAT з seed: однаков╕ входи дають однаковий том. }
function EspVolumeId(const Seed: string): LongWord;

function EspPopulate(const ImagePath, Seed: string; const Sources: TFatSources;
  out Err: string): Boolean;

implementation

uses
  bazar_sha256;

function EspVolumeId(const Seed: string): LongWord;
var
  H: string;
begin
  H := Sha256String('wsm-fat-volid-v1|' + Seed);
  Result := LongWord(StrToInt64('$' + Copy(H, 1, 8)));
end;

function FileHash(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    Result := Sha256Stream(F);
  finally
    F.Free;
  end;
end;

function EspPopulate(const ImagePath, Seed: string; const Sources: TFatSources;
  out Err: string): Boolean;
var
  Summary: TGptSummary;
  I, J, EspIndex: Integer;
  Base: Int64;
  Count: QWord;
  F: TFileStream;
  Listing: TFatListings;
  Vid: LongWord;
  Hit: Boolean;
begin
  Result := False;
  Err := GptPathRefusal(ImagePath);
  if Err <> '' then
    Exit;
  if not GptVerifyImage(ImagePath, Summary, Err) then
  begin
    Err := 'образ не пройшов перев╕рку GPT: ' + Err;
    Exit;
  end;
  EspIndex := -1;
  for I := 0 to High(Summary.Entries) do
    if SameText(Summary.Entries[I].TypeGuid, GuidEsp) then
    begin
      if EspIndex >= 0 then
      begin
        Err := 'у GPT б╕льше одного розд╕лу ESP';
        Exit;
      end;
      EspIndex := I;
    end;
  if EspIndex < 0 then
  begin
    Err := 'у GPT нема╓ розд╕лу ESP';
    Exit;
  end;
  Base := Int64(Summary.Entries[EspIndex].FirstLba) * 512;
  Count := Summary.Entries[EspIndex].LastLba - Summary.Entries[EspIndex].FirstLba + 1;

  try
    F := TFileStream.Create(ImagePath, fmOpenReadWrite or fmShareDenyWrite);
    try
      if not FatFormat(F, Base, Count, 'WSM-ESP', EspVolumeId(Seed), Sources, Err) then
        Exit;
      if not FatVerify(F, Base, Count, Listing, Vid, Err) then
      begin
        Err := 'щойно записана FAT32 не пройшла перев╕рку: ' + Err;
        Exit;
      end;
      if Vid <> EspVolumeId(Seed) then
      begin
        Err := '╕дентиф╕катор тому п╕сля запису не зб╕га╓ться';
        Exit;
      end;
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      Err := 'ESP: ' + E.Message;
      Exit;
    end;
  end;

  { Кожен вих╕дний файл ма╓ бути в перел╕ку з тим самим SHA-256. }
  for I := 0 to High(Sources) do
  begin
    Hit := False;
    for J := 0 to High(Listing) do
      if (not Listing[J].IsDir) and (Listing[J].Path = Sources[I].Path) then
      begin
        Hit := Listing[J].Sha256 = FileHash(Sources[I].SourceFile);
        Break;
      end;
    if not Hit then
    begin
      Err := 'файл ' + Sources[I].Path + ' у ESP не зб╕га╓ться з вих╕дним';
      Exit;
    end;
  end;
  { Таблицю GPT запис у ESP не зачепив. }
  if not GptVerifyImage(ImagePath, Summary, Err) then
  begin
    Err := 'GPT пошкоджено п╕сля запису ESP: ' + Err;
    Exit;
  end;
  Err := '';
  Result := True;
end;

end.
