{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Службовий вх╕д до wsm_gpt_image для зб╕рки й CI (не ╕нтерфейс для людини, #1653):
    wsm-gpt-image make ФАЙЛ РОЗМ╤Р_М╕Б ESP_М╕Б SEED [ШЛЯХ_В_ESP=ФАЙЛ ...]
    wsm-gpt-image verify ФАЙЛ
  Пише лише у звичайний файл, який ще не ╕сну╓; пристро╖ в╕дхиляються модулем. }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

program wsm_gpt_image_tool;

uses
  SysUtils, wsm_gpt_image, wsm_fat32, wsm_esp_image;

procedure Usage;
begin
  WriteLn(StdErr, 'usage: wsm-gpt-image make FILE SIZE_MIB ESP_MIB SEED [ESP_PATH=SOURCE ...]');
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
  Sources: TFatSources;
  I, Eq: Integer;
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
      WriteLn(StdErr, 'помилка: SIZE_MIB ма╓ бути числом 1..1048576');
      Halt(2);
    end;
    Size := Size * 1024 * 1024;
    Val(ParamStr(4), EspMib, Code);
    if Code <> 0 then
    begin
      WriteLn(StdErr, 'помилка: ESP_MIB ма╓ бути числом');
      Halt(2);
    end;
    if not GptDefaultLayout(Size, EspMib, ParamStr(5), Entries, Err) then
    begin
      WriteLn(StdErr, 'в╕дмова: ', Err);
      Halt(1);
    end;
    if not GptWriteImage(ParamStr(2), Size, ParamStr(5), Entries, Err) then
    begin
      WriteLn(StdErr, 'в╕дмова: ', Err);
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
          WriteLn(StdErr, 'помилка: оч╕ку╓ться ШЛЯХ_В_ESP=ФАЙЛ, а не ', ParamStr(I));
          DeleteFile(ParamStr(2));
          Halt(2);
        end;
        Sources[I - 6].Path := Copy(ParamStr(I), 1, Eq - 1);
        Sources[I - 6].SourceFile := Copy(ParamStr(I), Eq + 1, Length(ParamStr(I)));
      end;
      if not EspPopulate(ParamStr(2), ParamStr(5), Sources, Err) then
      begin
        WriteLn(StdErr, 'в╕дмова ESP: ', Err);
        DeleteFile(ParamStr(2));
        Halt(1);
      end;
    end;
    if not GptVerifyImage(ParamStr(2), Summary, Err) then
    begin
      WriteLn(StdErr, 'щойно записаний образ не пройшов перев╕рку: ', Err);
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
      WriteLn(StdErr, 'в╕дмова: ', Err);
      Halt(1);
    end;
    PrintSummary(Summary);
  end
  else
    Usage;
end.
