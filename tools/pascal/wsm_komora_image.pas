{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  "Комора" у GPT-образ╕ (#1653, ADR 0044, P2): знаходить ╓диний розд╕л "Linux filesystem
  data" (так званий /bazar), формату╓ його в "Комору" з вих╕дних тек ╕ чита╓ назад.
  Працю╓ лише з╕ звичайним файлом-образом, який створив wsm_gpt_image; шлях
  перев╕ря╓ться так само, як там (пристро╖ в╕дхиляються). Таблицю GPT не зм╕ню╓, ╕ це
  перев╕ря╓ться п╕сля запису.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit wsm_komora_image;

interface

uses
  SysUtils, Classes, wsm_gpt_image, wsm_komora_write;

type
  TKomoraPlace = record
    Base: Int64;          { байт початку розд╕лу в образ╕ }
    Blocks: QWord;        { блок╕в по 4 К╕Б }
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
    Err := 'образ не пройшов перев╕рку GPT: ' + Err;
    Exit;
  end;
  DataIndex := -1;
  for I := 0 to High(Summary.Entries) do
    if SameText(Summary.Entries[I].TypeGuid, GuidLinuxData) then
    begin
      if DataIndex >= 0 then
      begin
        Err := 'у GPT б╕льше одного розд╕лу Linux data';
        Exit;
      end;
      DataIndex := I;
    end;
  if DataIndex < 0 then
  begin
    Err := 'у GPT нема╓ розд╕лу Linux data для /bazar';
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
        Err := 'щойно записана "Комора" не пройшла перев╕рку: ' + Err;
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
    Err := 'GPT пошкоджено п╕сля запису "Комори": ' + Err;
    Exit;
  end;
  Err := '';
  Result := True;
end;

end.
