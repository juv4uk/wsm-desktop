{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Append-only журнал викликів інструментів агента (#1255).

  Єдина операція запису - AuditAppend. Шлях належить системній конфігурації,
  а не агентському запиту. Файл відкривається з O_APPEND, режим примусово 0600,
  кожен повний JSONL-запис синхронізується через fsync до успішного повернення.
  Аргументи й результат проходять рекурсивне маскування секретних полів.

  Модуль навмисно не має API читання, очищення, truncation, заміни чи вимкнення.
  Перегляд і політика журналу належать GUI/системі, не агенту.
}
unit vy_audit;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  AuditMaxJsonBytes = 16384;
  AuditMaxLineBytes = 32768;
  AuditMaxJsonDepth = 24;

type
  TAuditEntry = record
    Profile: string;
    Tool: string;
    ArgumentsJson: string;
    ResultJson: string;
  end;

{ Перевіряє межі, розбирає JSON і повертає копію з маскуванням секретних полів. }
function AuditSanitizeJson(const Source: string; var Sanitized: string): string;

{ Додає один JSONL-запис. Порожній результат означає: запис і fsync успішні. }
function AuditAppend(const Path: string; const Entry: TAuditEntry): string;

implementation

uses
  SysUtils, DateUtils, fpjson, jsonparser, vy_mcp_json
  {$IFDEF UNIX}, BaseUnix, Unix{$ENDIF};

function JsonBoundsOk(const S: string): Boolean;
var
  I, Depth: LongInt;
  InString, Escaped: Boolean;
begin
  JsonBoundsOk := False;
  if (Length(S) = 0) or (Length(S) > AuditMaxJsonBytes) then
    Exit;
  Depth := 0;
  InString := False;
  Escaped := False;
  for I := 1 to Length(S) do
  begin
    if InString then
    begin
      if Escaped then
        Escaped := False
      else if S[I] = '\' then
        Escaped := True
      else if S[I] = '"' then
        InString := False;
    end
    else
      case S[I] of
        '"': InString := True;
        '{', '[':
          begin
            Inc(Depth);
            if Depth > AuditMaxJsonDepth then
              Exit;
          end;
        '}', ']':
          begin
            Dec(Depth);
            if Depth < 0 then
              Exit;
          end;
      end;
  end;
  JsonBoundsOk := (Depth = 0) and not InString and not Escaped;
end;

function SecretKey(const Name: string): Boolean;
var
  I: LongInt;
  Normalized: string;
begin
  Normalized := '';
  for I := 1 to Length(Name) do
    if (Name[I] in ['A'..'Z']) then
      Normalized := Normalized + Chr(Ord(Name[I]) + 32)
    else if Name[I] in ['a'..'z', '0'..'9'] then
      Normalized := Normalized + Name[I];

  SecretKey :=
    (Pos('password', Normalized) > 0) or
    (Pos('passwd', Normalized) > 0) or
    (Pos('token', Normalized) > 0) or
    (Pos('secret', Normalized) > 0) or
    (Pos('authorization', Normalized) > 0) or
    (Pos('credential', Normalized) > 0) or
    (Pos('apikey', Normalized) > 0) or
    (Pos('accesskey', Normalized) > 0) or
    (Pos('cookie', Normalized) > 0) or
    (Pos('bearer', Normalized) > 0) or
    (Pos('privatekey', Normalized) > 0) or
    (Pos('clientkey', Normalized) > 0);
end;

function SafeCopy(const Data: TJSONData): TJSONData;
var
  I: LongInt;
  Obj: TJSONObject;
  Arr: TJSONArray;
  Name: string;
begin
  case Data.JSONType of
    jtObject:
      begin
        Obj := TJSONObject.Create;
        for I := 0 to TJSONObject(Data).Count - 1 do
        begin
          Name := TJSONObject(Data).Names[I];
          if SecretKey(Name) then
            Obj.Add(Name, TJSONString.Create('[REDACTED]'))
          else
            Obj.Add(Name, SafeCopy(TJSONObject(Data).Items[I]));
        end;
        SafeCopy := Obj;
      end;
    jtArray:
      begin
        Arr := TJSONArray.Create;
        for I := 0 to TJSONArray(Data).Count - 1 do
          Arr.Add(SafeCopy(TJSONArray(Data).Items[I]));
        SafeCopy := Arr;
      end;
  else
    SafeCopy := GetJSON(Data.AsJSON);
  end;
end;

function AuditSanitizeJson(const Source: string; var Sanitized: string): string;
var
  Parsed, Clean: TJSONData;
begin
  Sanitized := '';
  AuditSanitizeJson := '';
  if not JsonBoundsOk(Source) then
    Exit('JSON порожній, завеликий або перевищує межу вкладеності');
  if not JsonWellFormed(Source) then
    Exit('JSON не пройшов перевірку');
  Parsed := nil;
  Clean := nil;
  Parsed := GetJSON(Source);
  if Parsed = nil then
  begin
    Sanitized := '';
    Clean.Free;
    Parsed.Free;
    Exit('JSON не розібрано');
  end;
  Clean := SafeCopy(Parsed);
  Sanitized := Clean.AsJSON;
  Clean.Free;
  Parsed.Free;
end;

function SafeIdentifier(const S: string): Boolean;
var
  I: LongInt;
begin
  SafeIdentifier := (Length(S) > 0) and (Length(S) <= 128);
  if not SafeIdentifier then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-', ':']) then
      Exit(False);
end;

function AuditAppend(const Path: string; const Entry: TAuditEntry): string;
var
  SafeArgs, SafeResult, Line: string;
  ArgsData, ResultData: TJSONData;
  RecordData: TJSONObject;
  Offset, Written, FD: LongInt;
  Info: Stat;
begin
  AuditAppend := '';
  if (Path = '') or (Length(Path) > 1024) then
    Exit('неприпустимий шлях журналу');
  if not SafeIdentifier(Entry.Profile) then
    Exit('неприпустиме ім''я профілю');
  if not SafeIdentifier(Entry.Tool) then
    Exit('неприпустиме ім''я інструмента');

  AuditAppend := AuditSanitizeJson(Entry.ArgumentsJson, SafeArgs);
  if AuditAppend <> '' then
    Exit('аргументи: ' + AuditAppend);
  ResultData := nil;
  ArgsData := nil;
  RecordData := nil;
  ArgsData := GetJSON(SafeArgs);
  if (ArgsData = nil) or (ArgsData.JSONType <> jtObject) then
  begin
    RecordData.Free;
    ArgsData.Free;
    ResultData.Free;
    Exit('аргументи інструмента мають бути JSON-об''єктом');
  end;

  AuditAppend := AuditSanitizeJson(Entry.ResultJson, SafeResult);
  if AuditAppend <> '' then
  begin
    RecordData.Free;
    ArgsData.Free;
    ResultData.Free;
    Exit('результат: ' + AuditAppend);
  end;
  ResultData := GetJSON(SafeResult);

  RecordData := TJSONObject.Create;
  RecordData.Add('timestamp_unix', DateTimeToUnix(Now, False));
  RecordData.Add('profile', Entry.Profile);
  RecordData.Add('tool', Entry.Tool);
  RecordData.Add('arguments', ArgsData);
  ArgsData := nil;
  RecordData.Add('result', ResultData);
  ResultData := nil;
  Line := RecordData.AsJSON + #10;
  RecordData.Free;
  ArgsData.Free;
  ResultData.Free;

  if Length(Line) > AuditMaxLineBytes then
    Exit('запис журналу завеликий');

  {$IFDEF UNIX}
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_APPEND or O_NOFOLLOW or O_NONBLOCK, &600);
  if FD < 0 then
    Exit('не вдалося відкрити журнал для дописування');
  if fpFStat(FD, Info) <> 0 then
  begin
    fpClose(FD);
    Exit('не вдалося перевірити відкритий файл журналу');
  end;
  if not fpS_ISREG(Info.st_mode) then
  begin
    fpClose(FD);
    Exit('журнал має бути звичайним файлом');
  end;
  if (Info.st_mode and &777) <> &600 then
  begin
    fpClose(FD);
    Exit('права наявного журналу мають бути рівно 0600');
  end;
  if fpFlock(FD, LOCK_EX) <> 0 then
  begin
    fpClose(FD);
    Exit('не вдалося заблокувати журнал для атомарного дописування');
  end;
  Offset := 0;
  while Offset < Length(Line) do
  begin
    Written := fpWrite(FD, @Line[Offset + 1], Length(Line) - Offset);
    if Written <= 0 then
    begin
      fpFlock(FD, LOCK_UN);
      fpClose(FD);
      Exit('не вдалося повністю дописати запис журналу');
    end;
    Inc(Offset, Written);
  end;
  if fpfsync(FD) <> 0 then
  begin
    fpFlock(FD, LOCK_UN);
    fpClose(FD);
    Exit('fsync журналу завершився помилкою');
  end;
  fpFlock(FD, LOCK_UN);
  fpClose(FD);
  AuditAppend := '';
  {$ELSE}
  AuditAppend := 'журнал агента доступний лише в Unix-системі';
  {$ENDIF}
end;

end.
