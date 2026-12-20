{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_audit_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, Classes, BaseUnix, fpjson, jsonparser, vy_audit;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function ReadAll(const Path: string): string;
var
  S: TStringList;
begin
  S := TStringList.Create;
  try
    S.LoadFromFile(Path);
    Result := S.Text;
  finally
    S.Free;
  end;
end;

procedure Run;
var
  Entry: TAuditEntry;
  Path, Err, FirstLine, Text: string;
  Lines: TStringList;
  Parsed: TJSONData;
  Info: Stat;
  Clean, BeforeText: string;
begin
  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-agent-audit-' + IntToStr(GetTickCount64) + '.jsonl';
  DeleteFile(Path);

  Entry.Profile := 'owner-agent';
  Entry.Tool := 'files.read';
  Entry.ArgumentsJson :=
    '{"path":"notes.txt","api_token":"TOP_SECRET_1","nested":{"password":"PW_2","ok":true}}';
  Entry.ResultJson :=
    '{"read":true,"accessToken":"TOKEN_3","count":1}';

  Err := AuditAppend(Path, Entry);
  Check('перший запис дода╓ться без помилки', Err = '');
  Check('файл створено', FileExists(Path));
  Check('права журналу обмежен╕ власником (0600)',
    (fpStat(PChar(Path), Info) = 0) and ((Info.st_mode and &777) = &600));
  Check('FIFO не прийма╓ться як файл журналу',
    (fpMkFifo(PChar(Path + '.fifo'), &600) = 0) and
    (AuditAppend(Path + '.fifo', Entry) <> ''));
  fpUnlink(PChar(Path + '.fifo'));
  Text := ReadAll(Path);
  Check('секрети з аргумент╕в ╕ результату не потрапили в журнал',
    (Pos('TOP_SECRET_1', Text) = 0) and
    (Pos('PW_2', Text) = 0) and
    (Pos('TOKEN_3', Text) = 0));
  Check('секретн╕ поля зам╕нен╕ маркером',
    (Pos('[REDACTED]', Text) > 0) and (Pos('notes.txt', Text) > 0));

  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Path);
    FirstLine := Lines[0];
  finally
    Lines.Free;
  end;

  Entry.Tool := 'system.info';
  Entry.ArgumentsJson := '{"verbose":false}';
  Entry.ResultJson := '{"state":"ready"}';
  Err := AuditAppend(Path, Entry);
  Check('другий запис допису╓ться', Err = '');
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Path);
    Check('журнал м╕стить р╕вно два рядки', Lines.Count = 2);
    Check('перший рядок не зм╕нено другим дописуванням',
      (Lines.Count = 2) and (Lines[0] = FirstLine));
    Check('другий рядок м╕стить новий виклик', (Lines.Count = 2) and
      (Pos('system.info', Lines[1]) > 0));
  finally
    Lines.Free;
  end;

  BeforeText := ReadAll(Path);
  Entry.ArgumentsJson := '{"broken":';
  Check('некоректний JSON в╕дхиля╓ться до в╕дкриття файлу',
    AuditAppend(Path, Entry) <> '');
  Check('помилковий виклик не зм╕нив журнал', ReadAll(Path) = BeforeText);
  Entry.ArgumentsJson := '{"ok":true}';
  Entry.Profile := 'owner agent';
  Check('небезпечний ╕дентиф╕катор проф╕лю в╕дхиля╓ться',
    AuditAppend(Path, Entry) <> '');

  Check('JSON понад л╕м╕т байт╕в в╕дхиля╓ться',
    AuditSanitizeJson(StringOfChar('x', AuditMaxJsonBytes + 1), Clean) <> '');
  Check('надм╕рно вкладений JSON в╕дхиля╓ться',
    AuditSanitizeJson(StringOfChar('[', AuditMaxJsonDepth + 1) +
      '0' + StringOfChar(']', AuditMaxJsonDepth + 1), Clean) <> '');
  Check('секретн╕ заголовки й ключ╕ маскуються незалежно в╕д рег╕стру',
    (AuditSanitizeJson('{"Api-Key":"K","client_secret":"S","Cookie":"C","access_key":"A","Bearer":"B"}', Clean) = '') and
    (Pos('"[REDACTED]"', Clean) > 0) and
    (Pos('"K"', Clean) = 0) and (Pos('"C"', Clean) = 0) and
    (Pos('"A"', Clean) = 0) and (Pos('"B"', Clean) = 0));

  Parsed := nil;
  try
    Parsed := GetJSON('{"ok":true}');
    Check('FCL JSON доступний у тестовому середовищ╕',
      (Parsed <> nil) and (Parsed.JSONType = jtObject));
  finally
    Parsed.Free;
  end;

  DeleteFile(Path);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Run;
  WriteLn('Перев╕рок: ', Checks, '; помилок: ', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_AUDIT_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('VY_AUDIT_SELFTEST_FAIL');
  Halt(1);
end.
