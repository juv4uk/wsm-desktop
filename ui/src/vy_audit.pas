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

{$mode objfpc}{$H+}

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
    Exit('JSON '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA', '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C1#$C2#$CF' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' '#$CD#$C5#$D6#$D5' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$CF#$D3#$D4#$A6'');
  Parsed := nil;
  Clean := nil;
  try
    try
      Parsed := GetJSON(Source);
      if Parsed = nil then
        Exit('JSON '#$CE#$C5' '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF'');
      Clean := SafeCopy(Parsed);
      Sanitized := Clean.AsJSON;
    except
      on E: Exception do
      begin
        Sanitized := '';
        Exit('JSON '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5': ' + E.Message);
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
    Exit(#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5'');
  if not SafeIdentifier(Entry.Profile) then
    Exit(#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C5' '#$A6#$CD''''#$D1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');
  if not SafeIdentifier(Entry.Tool) then
    Exit(#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C5' '#$A6#$CD''''#$D1' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C1'');

  Result := AuditSanitizeJson(Entry.ArgumentsJson, SafeArgs);
  if Result <> '' then
    Exit(#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$C9': ' + Result);
  ResultData := nil;
  ArgsData := nil;
  RecordData := nil;
  try
    ArgsData := GetJSON(SafeArgs);
    if (ArgsData = nil) or (ArgsData.JSONType <> jtObject) then
      Exit(#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$C9' '#$A6#$CE#$D3#$D4#$D2#$D5#$CD#$C5#$CE#$D4#$C1' '#$CD#$C1#$C0#$D4#$D8' '#$C2#$D5#$D4#$C9' JSON-'#$CF#$C2''''#$A4#$CB#$D4#$CF#$CD'');

    Result := AuditSanitizeJson(Entry.ResultJson, SafeResult);
    if Result <> '' then
      Exit(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4': ' + Result);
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
    Exit(#$DA#$C1#$D0#$C9#$D3' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA'');

  {$IFDEF UNIX}
  FD := fpOpen(PChar(Path), O_WRONLY or O_CREAT or O_APPEND or O_NOFOLLOW or O_NONBLOCK, &600);
  if FD < 0 then
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$D6#$D5#$D2#$CE#$C1#$CC' '#$C4#$CC#$D1' '#$C4#$CF#$D0#$C9#$D3#$D5#$D7#$C1#$CE#$CE#$D1'');
  try
    if fpFStat(FD, Info) <> 0 then
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C9#$D4#$C9' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5'');
    if not fpS_ISREG(Info.st_mode) then
      Exit(#$D6#$D5#$D2#$CE#$C1#$CC' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CD' '#$C6#$C1#$CA#$CC#$CF#$CD'');
    if (Info.st_mode and &777) <> &600 then
      Exit(#$D0#$D2#$C1#$D7#$C1' '#$CE#$C1#$D1#$D7#$CE#$CF#$C7#$CF' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5' '#$CD#$C1#$C0#$D4#$D8' '#$C2#$D5#$D4#$C9' '#$D2#$A6#$D7#$CE#$CF' 0600');
    if fpFlock(FD, LOCK_EX) <> 0 then
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$D4#$C9' '#$D6#$D5#$D2#$CE#$C1#$CC' '#$C4#$CC#$D1' '#$C1#$D4#$CF#$CD#$C1#$D2#$CE#$CF#$C7#$CF' '#$C4#$CF#$D0#$C9#$D3#$D5#$D7#$C1#$CE#$CE#$D1'');
    try
      Offset := 0;
      while Offset < Length(Line) do
    begin
        Written := fpWrite(FD, @Line[Offset + 1], Length(Line) - Offset);
        if Written <= 0 then
          Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0' '#$C4#$CF#$D0#$C9#$D3#$C1#$D4#$C9' '#$DA#$C1#$D0#$C9#$D3' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5'');
        Inc(Offset, Written);
      end;
      if fpfsync(FD) <> 0 then
        Exit('fsync '#$D6#$D5#$D2#$CE#$C1#$CC#$D5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C9#$D7#$D3#$D1' '#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$C0'');
    finally
      fpFlock(FD, LOCK_UN);
    end;
  finally
    fpClose(FD);
  end;
  Result := '';
  {$ELSE}
  Result := #$D6#$D5#$D2#$CE#$C1#$CC' '#$C1#$C7#$C5#$CE#$D4#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CC#$C9#$DB#$C5' '#$D7' Unix-'#$D3#$C9#$D3#$D4#$C5#$CD#$A6'';
  {$ENDIF}
end;

end.
