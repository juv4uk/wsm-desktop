{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Службовий вхід до wsm_gpt_image для збірки й CI (не інтерфейс для людини, #1653):
    wsm-gpt-image make ФАЙЛ РОЗМІР_МіБ ESP_МіБ SEED [ШЛЯХ_В_ESP=ФАЙЛ ...]
    wsm-gpt-image verify ФАЙЛ
  Пише лише у звичайний файл, який ще не існує; пристрої відхиляються модулем. }
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

program wsm_gpt_image_tool;

uses
  SysUtils, wsm_gpt_image, wsm_fat32, wsm_esp_image, cwstring;

procedure Usage;
begin
  WriteLn(StdErr, 'usage: wsm-gpt-image make FILE SIZE_MIB ESP_MIB SEED [ESP_PATH=SOURCE ...]');
  WriteLn(StdErr, '       wsm-gpt-image verify FILE');
  Halt(2);
end;

procedure PrintSummary(const S: TGptSummary);
var
  I: LongInt;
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
  EspMib, Code: LongInt;
  Entries: TGptEntries;
  Sources: TFatSources;
  I, Eq: LongInt;
  Summary: TGptSummary;
  Err: string;
begin
  if ParamCount < 2 then
    Usage;
  if ParamStr(1) = 'make' then
  begin
    if ParamCount < 5 then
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
    if ParamCount > 5 then
    begin
      SetLength(Sources, ParamCount - 5);
      for I := 6 to ParamCount do
      begin
        Eq := Pos('=', ParamStr(I));
        if Eq < 2 then
        begin
          WriteLn(StdErr, 'помилка: очікується ШЛЯХ_В_ESP=ФАЙЛ, а не ', ParamStr(I));
          DeleteFile(ParamStr(2));
          Halt(2);
        end;
        Sources[I - 6].Path := Copy(ParamStr(I), 1, Eq - 1);
        Sources[I - 6].SourceFile := Copy(ParamStr(I), Eq + 1, Length(ParamStr(I)));
      end;
      if not EspPopulate(ParamStr(2), ParamStr(5), Sources, Err) then
      begin
        WriteLn(StdErr, 'відмова ESP: ', Err);
        DeleteFile(ParamStr(2));
        Halt(1);
      end;
    end;
    if not GptVerifyImage(ParamStr(2), Summary, Err) then
    begin
      WriteLn(StdErr, 'щойно записаний образ не пройшов перевірку: ', Err);
      DeleteFile(ParamStr(2));
      Halt(1);
    end;
    PrintSummary(Summary);
    if ParamCount > 5 then
      for I := 0 to High(Sources) do
        WriteLn('esp.file=', Sources[I].Path);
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
