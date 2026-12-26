{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_audit_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, BaseUnix, fpjson, jsonparser, vy_audit;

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
  F: File;
  Size: LongInt;
  Raw: string;
begin
  Result := '';
  Assign(F, Path);
  {$I-}
  Reset(F, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  Size := FileSize(F);
  if Size > 0 then
  begin
    SetLength(Raw, Size);
    BlockRead(F, Raw[1], Size);
  end;
  Close(F);
  Result := Raw;
end;

{ Те саме, що TStringList.Text: рядки через #10 і #10 у кінці. }
function LinesText(const Raw: string): string;
var
  I, Start: LongInt;
begin
  Result := '';
  Start := 1;
  I := 1;
  while I <= Length(Raw) do
  begin
    if (Raw[I] = #13) or (Raw[I] = #10) then
    begin
      Result := Result + Copy(Raw, Start, I - Start) + #10;
      if (Raw[I] = #13) and (I < Length(Raw)) and (Raw[I + 1] = #10) then
        Inc(I);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if Start <= Length(Raw) then
    Result := Result + Copy(Raw, Start, Length(Raw) - Start + 1) + #10;
end;

function LineCount(const Text: string): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
      Inc(Result);
end;

function LineAt(const Text: string; Index: LongInt): string;
var
  I, Start, N: LongInt;
begin
  Result := '';
  Start := 1;
  N := 0;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
    begin
      if N = Index then
      begin
        Result := Copy(Text, Start, I - Start);
        Exit;
      end;
      Inc(N);
      Start := I + 1;
    end;
end;

procedure Run;
var
  Entry: TAuditEntry;
  Path, Err, FirstLine, Text: string;
  LinesTextAll: string;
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
  Check('перший запис додається без помилки', Err = '');
  Check('файл створено', FileExists(Path));
  Check('права журналу обмежені власником (0600)',
    (fpStat(PChar(Path), Info) = 0) and ((Info.st_mode and &777) = &600));
  Check('FIFO не приймається як файл журналу',
    (fpMkFifo(PChar(Path + '.fifo'), &600) = 0) and
    (AuditAppend(Path + '.fifo', Entry) <> ''));
  fpUnlink(PChar(Path + '.fifo'));
  Text := LinesText(ReadAll(Path));
  Check('секрети з аргументів і результату не потрапили в журнал',
    (Pos('TOP_SECRET_1', Text) = 0) and
    (Pos('PW_2', Text) = 0) and
    (Pos('TOKEN_3', Text) = 0));
  Check('секретні поля замінені маркером',
    (Pos('[REDACTED]', Text) > 0) and (Pos('notes.txt', Text) > 0));

  LinesTextAll := LinesText(ReadAll(Path));
  FirstLine := LineAt(LinesTextAll, 0);

  Entry.Tool := 'system.info';
  Entry.ArgumentsJson := '{"verbose":false}';
  Entry.ResultJson := '{"state":"ready"}';
  Err := AuditAppend(Path, Entry);
  Check('другий запис дописується', Err = '');
  LinesTextAll := LinesText(ReadAll(Path));
  Check('журнал містить рівно два рядки', LineCount(LinesTextAll) = 2);
  Check('перший рядок не змінено другим дописуванням',
    (LineCount(LinesTextAll) = 2) and (LineAt(LinesTextAll, 0) = FirstLine));
  Check('другий рядок містить новий виклик', (LineCount(LinesTextAll) = 2) and
    (Pos('system.info', LineAt(LinesTextAll, 1)) > 0));

  BeforeText := LinesText(ReadAll(Path));
  Entry.ArgumentsJson := '{"broken":';
  Check('некоректний JSON відхиляється до відкриття файлу',
    AuditAppend(Path, Entry) <> '');
  Check('помилковий виклик не змінив журнал', LinesText(ReadAll(Path)) = BeforeText);
  Entry.ArgumentsJson := '{"ok":true}';
  Entry.Profile := 'owner agent';
  Check('небезпечний ідентифікатор профілю відхиляється',
    AuditAppend(Path, Entry) <> '');

  Check('JSON понад ліміт байтів відхиляється',
    AuditSanitizeJson(StringOfChar('x', AuditMaxJsonBytes + 1), Clean) <> '');
  Check('надмірно вкладений JSON відхиляється',
    AuditSanitizeJson(StringOfChar('[', AuditMaxJsonDepth + 1) +
      '0' + StringOfChar(']', AuditMaxJsonDepth + 1), Clean) <> '');
  Check('секретні заголовки й ключі маскуються незалежно від регістру',
    (AuditSanitizeJson('{"Api-Key":"K","client_secret":"S","Cookie":"C","access_key":"A","Bearer":"B"}', Clean) = '') and
    (Pos('"[REDACTED]"', Clean) > 0) and
    (Pos('"K"', Clean) = 0) and (Pos('"C"', Clean) = 0) and
    (Pos('"A"', Clean) = 0) and (Pos('"B"', Clean) = 0));

  Parsed := GetJSON('{"ok":true}');
  Check('FCL JSON доступний у тестовому середовищі',
    (Parsed <> nil) and (Parsed.JSONType = jtObject));
  Parsed.Free;

  DeleteFile(Path);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Run;
  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_AUDIT_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('VY_AUDIT_SELFTEST_FAIL');
  Halt(1);
end.
