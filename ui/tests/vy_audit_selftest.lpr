{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_audit_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '');
  Check(#$C6#$C1#$CA#$CC' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', FileExists(Path));
  Check(#$D0#$D2#$C1#$D7#$C1' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$A6' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$CF#$CD' (0600)',
    (fpStat(PChar(Path), Info) = 0) and ((Info.st_mode and &777) = &600));
  Check('FIFO '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$C6#$C1#$CA#$CC' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5'',
    (fpMkFifo(PChar(Path + '.fifo'), &600) = 0) and
    (AuditAppend(Path + '.fifo', Entry) <> ''));
  fpUnlink(PChar(Path + '.fifo'));
  Text := ReadAll(Path);
  Check(#$D3#$C5#$CB#$D2#$C5#$D4#$C9' '#$DA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7' '#$A6' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4#$D5' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$C1#$D0#$C9#$CC#$C9' '#$D7' '#$D6#$D5#$D2#$CE#$C1#$CC'',
    (Pos('TOP_SECRET_1', Text) = 0) and
    (Pos('PW_2', Text) = 0) and
    (Pos('TOKEN_3', Text) = 0));
  Check(#$D3#$C5#$CB#$D2#$C5#$D4#$CE#$A6' '#$D0#$CF#$CC#$D1' '#$DA#$C1#$CD#$A6#$CE#$C5#$CE#$A6' '#$CD#$C1#$D2#$CB#$C5#$D2#$CF#$CD'',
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
  Check(#$C4#$D2#$D5#$C7#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$C4#$CF#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1'', Err = '');
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(Path);
    Check(#$D6#$D5#$D2#$CE#$C1#$CC' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D2#$A6#$D7#$CE#$CF' '#$C4#$D7#$C1' '#$D2#$D1#$C4#$CB#$C9'', Lines.Count = 2);
    Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF' '#$C4#$D2#$D5#$C7#$C9#$CD' '#$C4#$CF#$D0#$C9#$D3#$D5#$D7#$C1#$CE#$CE#$D1#$CD'',
      (Lines.Count = 2) and (Lines[0] = FirstLine));
    Check(#$C4#$D2#$D5#$C7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CE#$CF#$D7#$C9#$CA' '#$D7#$C9#$CB#$CC#$C9#$CB'', (Lines.Count = 2) and
      (Pos('system.info', Lines[1]) > 0));
  finally
    Lines.Free;
  end;

  BeforeText := ReadAll(Path);
  Entry.ArgumentsJson := '{"broken":';
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' JSON '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$C6#$C1#$CA#$CC#$D5'',
    AuditAppend(Path, Entry) <> '');
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$CF#$D7#$C9#$CA' '#$D7#$C9#$CB#$CC#$C9#$CB' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7' '#$D6#$D5#$D2#$CE#$C1#$CC'', ReadAll(Path) = BeforeText);
  Entry.ArgumentsJson := '{"ok":true}';
  Entry.Profile := 'owner agent';
  Check(#$CE#$C5#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    AuditAppend(Path, Entry) <> '');

  Check('JSON '#$D0#$CF#$CE#$C1#$C4' '#$CC#$A6#$CD#$A6#$D4' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    AuditSanitizeJson(StringOfChar('x', AuditMaxJsonBytes + 1), Clean) <> '');
  Check(#$CE#$C1#$C4#$CD#$A6#$D2#$CE#$CF' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA' JSON '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    AuditSanitizeJson(StringOfChar('[', AuditMaxJsonDepth + 1) +
      '0' + StringOfChar(']', AuditMaxJsonDepth + 1), Clean) <> '');
  Check(#$D3#$C5#$CB#$D2#$C5#$D4#$CE#$A6' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C9' '#$CA' '#$CB#$CC#$C0#$DE#$A6' '#$CD#$C1#$D3#$CB#$D5#$C0#$D4#$D8#$D3#$D1' '#$CE#$C5#$DA#$C1#$CC#$C5#$D6#$CE#$CF' '#$D7#$A6#$C4' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5'',
    (AuditSanitizeJson('{"Api-Key":"K","client_secret":"S","Cookie":"C","access_key":"A","Bearer":"B"}', Clean) = '') and
    (Pos('"[REDACTED]"', Clean) > 0) and
    (Pos('"K"', Clean) = 0) and (Pos('"C"', Clean) = 0) and
    (Pos('"A"', Clean) = 0) and (Pos('"B"', Clean) = 0));

  Parsed := nil;
  try
    Parsed := GetJSON('{"ok":true}');
    Check('FCL JSON '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D5' '#$D4#$C5#$D3#$D4#$CF#$D7#$CF#$CD#$D5' '#$D3#$C5#$D2#$C5#$C4#$CF#$D7#$C9#$DD#$A6'',
      (Parsed <> nil) and (Parsed.JSONType = jtObject));
  finally
    Parsed.Free;
  end;

  DeleteFile(Path);
end;

begin
  Run;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_AUDIT_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('VY_AUDIT_SELFTEST_FAIL');
  Halt(1);
end.
