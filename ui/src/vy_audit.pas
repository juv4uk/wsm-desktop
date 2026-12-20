{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Append-only журнал виклик╕в ╕нструмент╕в агента (#1255).

  ╢дина операц╕я запису - AuditAppend. Шлях належить системн╕й конф╕гурац╕╖,
  а не агентському запиту. Файл в╕дкрива╓ться з O_APPEND, режим примусово 0600,
  кожен повний JSONL-запис синхрон╕зу╓ться через fsync до усп╕шного повернення.
  Аргументи й результат проходять рекурсивне маскування секретних пол╕в.

  Модуль навмисно не ма╓ API читання, очищення, truncation, зам╕ни чи вимкнення.
  Перегляд ╕ пол╕тика журналу належать GUI/систем╕, не агенту.
}
unit vy_audit;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

{ Перев╕ря╓ меж╕, розбира╓ JSON ╕ поверта╓ коп╕ю з маскуванням секретних пол╕в. }
function AuditSanitizeJson(const Source: string; out Sanitized: string): string;

{ Дода╓ один JSONL-запис. Порожн╕й результат означа╓: запис ╕ fsync усп╕шн╕. }
function AuditAppend(const Path: string; const Entry: TAuditEntry): string;

implementation

uses
  SysUtils, DateUtils, fpjson, jsonparser
  {$IFDEF UNIX}, BaseUnix, Unix{$ENDIF};

function JsonBoundsOk(const S: string): Boolean;
var
  I, Depth: LongInt;
  InString, Escaped: Boolean;
begin
  Result := False;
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
  Result := (Depth = 0) and not InString and not Escaped;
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

  Result :=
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
        Result := Obj;
      end;
    jtArray:
      begin
        Arr := TJSONArray.Create;
        for I := 0 to TJSONArray(Data).Count - 1 do
          Arr.Add(SafeCopy(TJSONArray(Data).Items[I]));
        Result := Arr;
      end;
  else
    Result := GetJSON(Data.AsJSON);
  end;
end;

function AuditSanitizeJson(const Source: string; out Sanitized: string): string;
var
  Parsed, Clean: TJSONData;
begin
  Sanitized := '';
  Result := '';
  if not JsonBoundsOk(Source) then
    Exit('JSON порожн╕й, завеликий або перевищу╓ межу вкладеност╕');
  Parsed := nil;
  Clean := nil;
  try
    try
      Parsed := GetJSON(Source);
      if Parsed = nil then
        Exit('JSON не роз╕брано');
      Clean := SafeCopy(Parsed);
      Sanitized := Clean.AsJSON;
    except
      on E: Exception do
      begin
        Sanitized := '';
        Exit('JSON не пройшов перев╕рку: ' + E.Message);
      end;
    end;
  finally
    Clean.Free;
    Parsed.Free;
  end;
end;

function SafeIdentifier(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := (Length(S) > 0) and (Length(S) <= 128);
  if not Result then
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
  Result := '';
  if (Path = '') or (Length(Path) > 1024) then
    Exit('неприпустимий шлях журналу');
  if not SafeIdentifier(Entry.Profile) then
    Exit('неприпустиме ╕м''я проф╕лю');
  if not SafeIdentifier(Entry.Tool) then
    Exit('неприпустиме ╕м''я ╕нструмента');

  Result := AuditSanitizeJson(Entry.ArgumentsJson, SafeArgs);
  if Result <> '' then
    Exit('аргументи: ' + Result);
  ResultData := nil;
  ArgsData := nil;
  RecordData := nil;
  try
    ArgsData := GetJSON(SafeArgs);
    if (ArgsData = nil) or (ArgsData.JSONType <> jtObject) then
      Exit('аргументи ╕нструмента мають бути JSON-об''╓ктом');

    Result := AuditSanitizeJson(Entry.ResultJson, SafeResult);
    if Result <> '' then
      Exit('результат: ' + Result);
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
  finally
    RecordData.Free;
    ArgsData.Free;
    ResultData.Free;
  end;

  if Length(Line) > AuditMaxLineBytes then
    Exit('запис журналу завеликий');

  {$IFDEF UNIX}
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_APPEND or O_NOFOLLOW or O_NONBLOCK, &600);
  if FD < 0 then
    Exit('не вдалося в╕дкрити журнал для дописування');
  try
    if fpFStat(FD, Info) <> 0 then
      Exit('не вдалося перев╕рити в╕дкритий файл журналу');
    if not fpS_ISREG(Info.st_mode) then
      Exit('журнал ма╓ бути звичайним файлом');
    if (Info.st_mode and &777) <> &600 then
      Exit('права наявного журналу мають бути р╕вно 0600');
    if fpFlock(FD, LOCK_EX) <> 0 then
      Exit('не вдалося заблокувати журнал для атомарного дописування');
    try
      Offset := 0;
      while Offset < Length(Line) do
    begin
        Written := fpWrite(FD, @Line[Offset + 1], Length(Line) - Offset);
        if Written <= 0 then
          Exit('не вдалося повн╕стю дописати запис журналу');
        Inc(Offset, Written);
      end;
      if fpfsync(FD) <> 0 then
        Exit('fsync журналу завершився помилкою');
    finally
      fpFlock(FD, LOCK_UN);
    end;
  finally
    fpClose(FD);
  end;
  Result := '';
  {$ELSE}
  Result := 'журнал агента доступний лише в Unix-систем╕';
  {$ENDIF}
end;

end.
