{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт початку validate_plan ╕з wsm_install/backend_guix.py.

  Перев╕ря╓, що план - це п╕дтверджений план верс╕╖ 0.1.0 для
  одного бекенда, без блокер╕в. Поверта╓ код ╕ пов╕домлення першо╖
  ж невдач╕ або порожн╕й код, якщо план прийнятний.

  Використання: wsm-validate-plan ПЛАН.json | --selftest }

program wsm_validate_plan;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, fpjson, jsonparser, wsm_canonical, bazar_sha256;

const
  BACKEND_ID = 'guix';
  PLAN_VERSION = '0.1.0';
  REPORT_ID_MIN = 16;
  REPORT_ID_MAX = 80;
  REPORT_SHA256_LEN = 64;

var
  FailCode: string = '';
  FailMsg: string = '';
  SelfChecks: LongInt = 0;
  SelfFailures: LongInt = 0;

procedure Require(Ok: Boolean; const Code, Msg: string);
begin
  if (not Ok) and (FailCode = '') then
  begin
    FailCode := Code;
    FailMsg := Msg;
  end;
end;

function GetS(D: TJSONData; const Name: string): string;
var
  C: TJSONData;
begin
  C := D.FindPath(Name);
  if (C = nil) or (C.JSONType = jtNull) then
    Exit('');
  Result := C.AsString;
end;

{ [A-Za-z0-9_-]{16,80} }
function MatchesReportId(const V: string): Boolean;
var
  i: LongInt;
begin
  if (Length(V) < 16) or (Length(V) > 80) then Exit(False);
  for i := 1 to Length(V) do
    if not (V[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then Exit(False);
  Result := True;
end;

{ [0-9a-f]{64} }
function MatchesSha256(const V: string): Boolean;
var
  i: LongInt;
begin
  if Length(V) <> 64 then Exit(False);
  for i := 1 to Length(V) do
    if not (V[i] in ['0'..'9', 'a'..'f']) then Exit(False);
  Result := True;
end;

function GetB(D: TJSONData; const Name: string): Boolean;
var
  C: TJSONData;
begin
  C := D.FindPath(Name);
  Result := (C <> nil) and (C.JSONType = jtBoolean) and C.AsBoolean;
end;

function JsonList(D: TJSONData): string;
var
  i: LongInt;
begin
  Result := '[';
  if D <> nil then
    for i := 0 to D.Count - 1 do
    begin
      if i > 0 then Result := Result + ', ';
      if D.Items[i].JSONType = jtString then
        Result := Result + '''' + D.Items[i].AsString + ''''
      else
        Result := Result + D.Items[i].AsJSON;
    end;
  Result := Result + ']';
end;


function IsReportId(const Value: string): Boolean;
var
  I: SizeInt;
  Ch: Char;
begin
  Result := (Length(Value) >= REPORT_ID_MIN) and
    (Length(Value) <= REPORT_ID_MAX);
  if not Result then
    Exit;
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    if not (((Ch >= 'A') and (Ch <= 'Z')) or
      ((Ch >= 'a') and (Ch <= 'z')) or
      ((Ch >= '0') and (Ch <= '9')) or
      (Ch = '_') or (Ch = '-')) then
      Exit(False);
  end;
  Result := True;
end;

function IsLowerHexSha256(const Value: string): Boolean;
var
  I: SizeInt;
  Ch: Char;
begin
  Result := Length(Value) = REPORT_SHA256_LEN;
  if not Result then
    Exit;
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    if not (((Ch >= '0') and (Ch <= '9')) or
      ((Ch >= 'a') and (Ch <= 'f'))) then
      Exit(False);
  end;
  Result := True;
end;

procedure Validate(const Text: string);
var
  Plan, Backend, Blockers, Readiness, Roles, Actions, Exec, Copy, Source: TJSONData;
  SourceReport, ReportIdData, ReportShaData: TJSONData;
  Expected: string;
  i: LongInt;
  List: string;
begin
  FailCode := '';
  FailMsg := '';
  Plan := GetJSON(Text);
  try
    Require((Plan.JSONType = jtObject) and
      (GetS(Plan, 'plan_version') = PLAN_VERSION),
      'plan.version', 'unsupported plan version; expected 0.1.0');
    if FailCode <> '' then Exit;

    Backend := Plan.FindPath('backend');
    Require((Backend <> nil) and (Backend.JSONType = jtObject),
      'plan.backend_shape', 'backend must be an object');
    if FailCode <> '' then Exit;

    Require(GetS(Backend, 'id') = BACKEND_ID,
      'plan.backend', 'this adapter only deploys ' + BACKEND_ID +
      ', got ' + GetS(Backend, 'id') + '; one installation has exactly one backend');
    if FailCode <> '' then Exit;

    Blockers := Plan.FindPath('blockers');
    Require((Blockers <> nil) and (Blockers.JSONType = jtArray),
      'plan.blockers_shape', 'blockers must be an array');
    if FailCode <> '' then Exit;

    List := '';
    for i := 0 to Blockers.Count - 1 do
    begin
      if List <> '' then List := List + ', ';
      List := List + Blockers.Items[i].AsString;
    end;
    Require(Blockers.Count = 0, 'plan.blockers',
      'plan has unresolved blockers: [' + List + ']');
    if FailCode <> '' then Exit;

    Readiness := Plan.FindPath('plan_readiness');
    Require((Readiness <> nil) and (Readiness.JSONType = jtObject),
      'plan.readiness_shape', 'plan_readiness must be an object');
    if FailCode <> '' then Exit;

    Require(GetB(Readiness, 'confirmable'), 'plan.not_confirmable',
      'plan is diagnostic-only; required user selections are still missing: ' +
      JsonList(Readiness.FindPath('required_user_actions')));
    if FailCode <> '' then Exit;

    Require(GetS(Plan, 'plan_mode') = 'dry-run', 'plan.mode',
      'Guix handoff accepts only a dry-run plan snapshot');
    if FailCode <> '' then Exit;

    Require(GetS(Plan, 'plan_status') = 'confirmation-ready',
      'plan.not_confirmation_ready',
      'only a confirmation-ready plan can enter the Guix handoff');
    if FailCode <> '' then Exit;

    Roles := Readiness.FindPath('missing_required_roles');
    Require((Roles <> nil) and (Roles.JSONType = jtArray),
      'plan.missing_roles_shape',
      'plan_readiness.missing_required_roles must be an array');
    if FailCode <> '' then Exit;
    Require(Roles.Count = 0, 'plan.missing_roles',
      'required device roles were never observed: ' + JsonList(Roles));
    if FailCode <> '' then Exit;

    Actions := Readiness.FindPath('required_user_actions');
    Require((Actions <> nil) and (Actions.JSONType = jtArray),
      'plan.user_actions_shape',
      'plan_readiness.required_user_actions must be an array');
    if FailCode <> '' then Exit;
    Require(Actions.Count = 0, 'plan.user_actions',
      'required user actions remain unresolved: ' + JsonList(Actions));
    if FailCode <> '' then Exit;

    Exec := Plan.FindPath('execution');
    Require((Exec <> nil) and (Exec.JSONType = jtObject),
      'plan.execution_shape', 'execution must be an object');
    if FailCode <> '' then Exit;

    Require(GetB(Exec, 'dry_run'), 'plan.dry_run',
      'plan was not produced in dry-run mode');
    if FailCode <> '' then Exit;

    Require(GetB(Exec, 'plan_confirmable'), 'plan.execution_not_confirmable',
      'execution.plan_confirmable must agree with plan_readiness.confirmable');
    if FailCode <> '' then Exit;

    Require(not GetB(Exec, 'mutations_authorized'), 'plan.mutations_authorized',
      'prepare-only handoff must not carry mutation authorization');
    if FailCode <> '' then Exit;

    Require(not GetB(Exec, 'backend_invoked'), 'plan.backend_invoked',
      'plan already claims backend execution; refusing to continue');
    if FailCode <> '' then Exit;

    Require(not GetB(Exec, 'disk_access_performed'), 'plan.disk_access',
      'plan already claims disk access; refusing to continue');
    if FailCode <> '' then Exit;

    Require(GetS(Plan, 'plan_sha256') <> '', 'plan.hash',
      'plan carries no plan_sha256; it cannot be confirmed');
    if FailCode <> '' then Exit;

    { Ориг╕нал: sha256(canonical_json(plan без plan_sha256)). }
    Copy := Plan.Clone;
    try
      TJSONObject(Copy).Delete('plan_sha256');
      Expected := Sha256String(CanonicalJson(Copy.AsJSON));
    finally
      Copy.Free;
    end;
    Require(GetS(Plan, 'plan_sha256') = Expected, 'plan.digest_mismatch',
      'plan contents do not match plan_sha256; refusing stale or modified plan data');

    Source := Plan.FindPath('source_report');
    Require((Source <> nil) and (Source.JSONType = jtObject),
      'plan.provenance',
      'source_report must be an object containing report identity and digest');
    if FailCode <> '' then Exit;

    Require(MatchesReportId(GetS(Source, 'report_id')), 'plan.report_id',
      'source_report.report_id must be 16-80 ASCII letters, digits, underscore or dash');
    if FailCode <> '' then Exit;

    Require(MatchesSha256(GetS(Source, 'sha256')), 'plan.report_sha256',
      'source_report.sha256 must be exactly 64 lowercase hexadecimal characters');

    { Паритет ╕з backend_guix.validate_plan: provenance перев╕ря╓ться
      п╕сля дайджесту плану, але до будь-якого handoff. }
    SourceReport := Plan.FindPath('source_report');
    Require((SourceReport <> nil) and
      (SourceReport.JSONType = jtObject),
      'plan.provenance',
      'source_report must be an object containing report identity and digest');
    if FailCode <> '' then Exit;

    ReportIdData := SourceReport.FindPath('report_id');
    Require((ReportIdData <> nil) and
      (ReportIdData.JSONType = jtString) and
      IsReportId(ReportIdData.AsString),
      'plan.report_id',
      'source_report.report_id must be 16-80 ASCII letters, digits, underscore or dash');
    if FailCode <> '' then Exit;

    ReportShaData := SourceReport.FindPath('sha256');
    Require((ReportShaData <> nil) and
      (ReportShaData.JSONType = jtString) and
      IsLowerHexSha256(ReportShaData.AsString),
      'plan.report_sha256',
      'source_report.sha256 must be exactly 64 lowercase hexadecimal characters');
  finally
    Plan.Free;
  end;
end;


{ --- Еталонн╕ перев╕рки source_report provenance --- }

function BuildSelfTestPlan(const SourceReportJSON: string): string;
var
  Plan: TJSONData;
  PlanText, Digest: string;
begin
  PlanText :=
    '{"plan_version":"0.1.0","backend":{"id":"guix"},"blockers":[],' +
    '"plan_readiness":{"confirmable":true,"missing_required_roles":[],' +
    '"required_user_actions":[]},"plan_mode":"dry-run",' +
    '"plan_status":"confirmation-ready",' +
    '"execution":{"dry_run":true,"plan_confirmable":true,' +
    '"mutations_authorized":false,"backend_invoked":false,' +
    '"disk_access_performed":false}';
  if SourceReportJSON <> '' then
    PlanText := PlanText + ',"source_report":' + SourceReportJSON;
  PlanText := PlanText + '}';

  Plan := GetJSON(PlanText);
  try
    Digest := Sha256String(CanonicalJson(Plan.AsJSON));
    TJSONObject(Plan).Add('plan_sha256', Digest);
    Result := Plan.AsJSON;
  finally
    Plan.Free;
  end;
end;

procedure CheckPlanCode(const Name, SourceReportJSON, ExpectedCode: string);
begin
  Inc(SelfChecks);
  Validate(BuildSelfTestPlan(SourceReportJSON));
  if FailCode = ExpectedCode then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(SelfFailures);
    WriteLn('FAIL: ', Name);
    WriteLn('  '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF': ', FailCode);
    WriteLn('  '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$CF': ', ExpectedCode);
  end;
end;

procedure RunSelfTest;
var
  GoodId, MaxId, LongId, GoodSha, UpperSha: string;
  GoodSource, MaxIdSource: string;
begin
  SelfChecks := 0;
  SelfFailures := 0;
  GoodId := '0123456789abcdef';
  MaxId := StringOfChar('b', REPORT_ID_MAX);
  LongId := StringOfChar('a', REPORT_ID_MAX + 1);
  GoodSha := StringOfChar('a', REPORT_SHA256_LEN);
  UpperSha := StringOfChar('A', REPORT_SHA256_LEN);
  GoodSource := '{"schema_version":"1.0","report_id":"' + GoodId +
    '","sha256":"' + GoodSha + '"}';
  MaxIdSource := '{"report_id":"' + MaxId +
    '","sha256":"' + GoodSha + '"}';

  WriteLn('== '#$F3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' provenance '#$D0#$CC#$C1#$CE#$D5' '#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$C3#$A6#$A7' ==');
  CheckPlanCode(#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' source_report '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', GoodSource, '');
  CheckPlanCode('report_id '#$DA' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0' 80 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    MaxIdSource, '');
  CheckPlanCode('source_report '#$A4' '#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C9#$CD' '#$CF#$C2''''#$A4#$CB#$D4#$CF#$CD'', '', 'plan.provenance');
  CheckPlanCode('source_report '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$CD#$C1#$D3#$C9#$D7'', '[]', 'plan.provenance');
  CheckPlanCode('report_id '#$A4' '#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C9#$CD'',
    '{"sha256":"' + GoodSha + '"}', 'plan.report_id');
  CheckPlanCode('report_id '#$CD#$D5#$D3#$C9#$D4#$D8' '#$C2#$D5#$D4#$C9' '#$D2#$D1#$C4#$CB#$CF#$CD'',
    '{"report_id":1234567890123456,"sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id '#$CD#$C1#$A4' '#$DD#$CF#$CE#$C1#$CA#$CD#$C5#$CE#$DB#$C5' 16 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'',
    '{"report_id":"0123456789abcde","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id '#$CD#$C1#$A4' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' 80 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'',
    '{"report_id":"' + LongId + '","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id '#$C4#$CF#$D0#$D5#$D3#$CB#$C1#$A4' '#$CC#$C9#$DB#$C5' ASCII alnum, dash '#$D4#$C1' underscore',
    '{"report_id":"0123456789abcde!","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('sha256 '#$A4' '#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C9#$CD'',
    '{"report_id":"' + GoodId + '"}', 'plan.report_sha256');
  CheckPlanCode('sha256 '#$CD#$D5#$D3#$C9#$D4#$D8' '#$C2#$D5#$D4#$C9' '#$D2#$D1#$C4#$CB#$CF#$CD'',
    '{"report_id":"' + GoodId + '","sha256":123}',
    'plan.report_sha256');
  CheckPlanCode('sha256 '#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' 64 '#$D3#$C9#$CD#$D7#$CF#$CC#$C9'',
    '{"report_id":"' + GoodId + '","sha256":"' +
      StringOfChar('a', REPORT_SHA256_LEN - 1) + '"}',
    'plan.report_sha256');
  CheckPlanCode('sha256 '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D5' '#$CE#$C9#$D6#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6'',
    '{"report_id":"' + GoodId + '","sha256":"' + UpperSha + '"}',
    'plan.report_sha256');
  CheckPlanCode('sha256 '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CC#$C9#$DB#$C5' hex-'#$D3#$C9#$CD#$D7#$CF#$CC#$C9'',
    '{"report_id":"' + GoodId + '","sha256":"' +
      StringOfChar('a', REPORT_SHA256_LEN - 1) + 'g"}',
    'plan.report_sha256');

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', IntToStr(SelfChecks), ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', IntToStr(SelfFailures));
  if SelfFailures <> 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end;

var
  F: TStringList;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;
  if ParamCount <> 1 then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': wsm-validate-plan '#$F0#$EC#$E1#$EE'.json | --selftest');
    Halt(2);
  end;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    Validate(F.Text);
  finally
    F.Free;
  end;
  if FailCode = '' then
    WriteLn('OK')
  else
    WriteLn(FailCode + '|' + FailMsg);
end.
