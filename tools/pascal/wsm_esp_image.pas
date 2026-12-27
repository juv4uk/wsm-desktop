{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  ESP в образі (#1653, зріз 2): знаходить у GPT-образі єдиний розділ ESP, форматує його
  як FAT32, кладе файли й одразу читає назад: SHA-256 кожного файла має збігтися з
  вихідним. Працює лише зі звичайним файлом-образом, який щойно створив
  wsm_gpt_image (шлях перевіряється так само, як там: пристрої відхиляються).
}
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

unit wsm_esp_image;

interface

uses
  SysUtils, Classes, wsm_gpt_image, wsm_fat32;

{ Ідентифікатор тому FAT з seed: однакові входи дають однаковий том. }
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
  I, J, EspIndex: LongInt;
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
    Err := 'образ не пройшов перевірку GPT: ' + Err;
    Exit;
  end;
  EspIndex := -1;
  for I := 0 to High(Summary.Entries) do
    if SameText(Summary.Entries[I].TypeGuid, GuidEsp) then
    begin
      if EspIndex >= 0 then
      begin
        Err := 'у GPT більше одного розділу ESP';
        Exit;
      end;
      EspIndex := I;
    end;
  if EspIndex < 0 then
  begin
    Err := 'у GPT немає розділу ESP';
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
        Err := 'щойно записана FAT32 не пройшла перевірку: ' + Err;
        Exit;
      end;
      if Vid <> EspVolumeId(Seed) then
      begin
        Err := 'ідентифікатор тому після запису не збігається';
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

  { Кожен вихідний файл має бути в переліку з тим самим SHA-256. }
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
      Err := 'файл ' + Sources[I].Path + ' у ESP не збігається з вихідним';
      Exit;
    end;
  end;
  { Таблицю GPT запис у ESP не зачепив. }
  if not GptVerifyImage(ImagePath, Summary, Err) then
  begin
    Err := 'GPT пошкоджено після запису ESP: ' + Err;
    Exit;
  end;
  Err := '';
  Result := True;
end;

end.
