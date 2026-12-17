{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Службовий вхід до wsm_gpt_image для збірки й CI (не інтерфейс для людини, #1653):
    wsm-gpt-image make ФАЙЛ РОЗМІР_МіБ ESP_МіБ SEED
    wsm-gpt-image verify ФАЙЛ
  Пише лише у звичайний файл, який ще не існує; пристрої відхиляються модулем. }
{$mode objfpc}{$H+}

program wsm_gpt_image_tool;

uses
  SysUtils, wsm_gpt_image;

procedure Usage;
begin
  WriteLn(StdErr, 'usage: wsm-gpt-image make FILE SIZE_MIB ESP_MIB SEED');
  WriteLn(StdErr, '       wsm-gpt-image verify FILE');
  Halt(2);
end;

procedure PrintSummary(const S: TGptSummary);
var
  I: Integer;
begin
  WriteLn('disk-guid=', S.DiskGuid);
  WriteLn('sectors=', S.TotalSectors);
  WriteLn('first-usable=', S.FirstUsable);
  WriteLn('last-usable=', S.LastUsable);
  for I := 0 to High(S.Entries) do
    WriteLn('part.', I + 1, '=', S.Entries[I].FirstLba, ' ', S.Entries[I].LastLba, ' ',
      S.Entries[I].TypeGuid, ' ', S.Entries[I].UniqueGuid, ' ', S.Entries[I].Name);
end;

var
  Size: Int64;
  EspMib, Code: Integer;
  Entries: TGptEntries;
  Summary: TGptSummary;
  Err: string;
begin
  if ParamCount < 2 then
    Usage;
  if ParamStr(1) = 'make' then
  begin
    if ParamCount <> 5 then
      Usage;
    Val(ParamStr(3), Size, Code);
    if (Code <> 0) or (Size < 1) or (Size > 1024 * 1024) then
    begin
      WriteLn(StdErr, 'помилка: SIZE_MIB має бути числом 1..1048576');
      Halt(2);
    end;
    Size := Size * 1024 * 1024;
    Val(ParamStr(4), EspMib, Code);
    if Code <> 0 then
    begin
      WriteLn(StdErr, 'помилка: ESP_MIB має бути числом');
      Halt(2);
    end;
    if not GptDefaultLayout(Size, EspMib, ParamStr(5), Entries, Err) then
    begin
      WriteLn(StdErr, 'відмова: ', Err);
      Halt(1);
    end;
    if not GptWriteImage(ParamStr(2), Size, ParamStr(5), Entries, Err) then
    begin
      WriteLn(StdErr, 'відмова: ', Err);
      Halt(1);
    end;
    if not GptVerifyImage(ParamStr(2), Summary, Err) then
    begin
      WriteLn(StdErr, 'щойно записаний образ не пройшов перевірку: ', Err);
      DeleteFile(ParamStr(2));
      Halt(1);
    end;
    PrintSummary(Summary);
  end
  else if ParamStr(1) = 'verify' then
  begin
    if ParamCount <> 2 then
      Usage;
    if not GptVerifyImage(ParamStr(2), Summary, Err) then
    begin
      WriteLn(StdErr, 'відмова: ', Err);
      Halt(1);
    end;
    PrintSummary(Summary);
  end
  else
    Usage;
end.
