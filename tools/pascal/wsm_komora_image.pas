{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  "Комора" у GPT-образі (#1653, ADR 0044, P2): знаходить єдиний розділ "Linux filesystem
  data" (так званий /bazar), форматує його в "Комору" з вихідних тек і читає назад.
  Працює лише зі звичайним файлом-образом, який створив wsm_gpt_image; шлях
  перевіряється так само, як там (пристрої відхиляються). Таблицю GPT не змінює, і це
  перевіряється після запису.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
unit wsm_komora_image;

interface

uses
  SysUtils, Classes, wsm_gpt_image, wsm_komora_write;

type
  TKomoraPlace = record
    Base: Int64;          { байт початку розділу в образі }
    Blocks: QWord;        { блоків по 4 КіБ }
    Generation: QWord;
  end;

function KomoraPopulate(const ImagePath, Seed: string; const Pkgs: TKwPackages;
  out Place: TKomoraPlace; out Err: string): Boolean;

implementation

function KomoraPopulate(const ImagePath, Seed: string; const Pkgs: TKwPackages;
  out Place: TKomoraPlace; out Err: string): Boolean;
var
  Summary: TGptSummary;
  I, DataIndex: Integer;
  F: TFileStream;
  Sectors: QWord;
begin
  Result := False;
  FillChar(Place, SizeOf(Place), 0);
  Err := GptPathRefusal(ImagePath);
  if Err <> '' then
    Exit;
  if not GptVerifyImage(ImagePath, Summary, Err) then
  begin
    Err := 'образ не пройшов перевірку GPT: ' + Err;
    Exit;
  end;
  DataIndex := -1;
  for I := 0 to High(Summary.Entries) do
    if SameText(Summary.Entries[I].TypeGuid, GuidLinuxData) then
    begin
      if DataIndex >= 0 then
      begin
        Err := 'у GPT більше одного розділу Linux data';
        Exit;
      end;
      DataIndex := I;
    end;
  if DataIndex < 0 then
  begin
    Err := 'у GPT немає розділу Linux data для /bazar';
    Exit;
  end;
  Place.Base := Int64(Summary.Entries[DataIndex].FirstLba) * 512;
  Sectors := Summary.Entries[DataIndex].LastLba - Summary.Entries[DataIndex].FirstLba + 1;
  Place.Blocks := (Sectors * 512) div 4096;
  try
    F := TFileStream.Create(ImagePath, fmOpenReadWrite or fmShareDenyWrite);
    try
      if not KomoraFormat(F, Place.Base, Place.Blocks, Seed, Pkgs, Err) then
        Exit;
      if not KomoraVerify(F, Place.Base, Place.Blocks, Pkgs, Place.Generation, Err) then
      begin
        Err := 'щойно записана "Комора" не пройшла перевірку: ' + Err;
        Exit;
      end;
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      Err := 'Комора: ' + E.Message;
      Exit;
    end;
  end;
  if not GptVerifyImage(ImagePath, Summary, Err) then
  begin
    Err := 'GPT пошкоджено після запису "Комори": ' + Err;
    Exit;
  end;
  Err := '';
  Result := True;
end;

end.
