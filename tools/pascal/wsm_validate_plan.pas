{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт початку validate_plan із wsm_install/backend_guix.py.

  Перевіряє, що план - це підтверджений план версії 0.1.0 для
  одного бекенда, без блокерів. Повертає код і повідомлення першої
  ж невдачі або порожній код, якщо план прийнятний.

  Використання: wsm-validate-plan ПЛАН.json | --selftest }

program wsm_validate_plan;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  SysUtils, Classes, fpjson, jsonparser, wsm_canonical, bazar_sha256, cwstring;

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
    begin GetS := ''; Exit; end;
  GetS := C.AsString;
end;

{ [A-Za-z0-9_-]⟨16,80⟩ }
function MatchesReportId(const V: string): Boolean;
var
  i: LongInt;
begin
  if (Length(V) < 16) or (Length(V) > 80) then begin MatchesReportId := False; Exit; end;
  for i := 1 to Length(V) do
    if not (V[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then begin MatchesReportId := False; Exit; end;
  MatchesReportId := True;
end;

{ [0-9a-f]⟨64⟩ }
function MatchesSha256(const V: string): Boolean;
var
  i: LongInt;
begin
  if Length(V) <> 64 then begin MatchesSha256 := False; Exit; end;
  for i := 1 to Length(V) do
    if not (V[i] in ['0'..'9', 'a'..'f']) then begin MatchesSha256 := False; Exit; end;
  MatchesSha256 := True;
end;

function GetB(D: TJSONData; const Name: string): Boolean;
var
  C: TJSONData;
begin
  C := D.FindPath(Name);
  GetB := (C <> nil) and (C.JSONType = jtBoolean) and C.AsBoolean;
end;

function JsonList(D: TJSONData): string;
var
  i: LongInt;
begin
  JsonList := '[';
  if D <> nil then
    for i := 0 to D.Count - 1 do
    begin
      if i > 0 then JsonList := JsonList + ', ';
      if D.Items[i].JSONType = jtString then
        JsonList := JsonList + '''' + D.Items[i].AsString + ''''
      else
        JsonList := JsonList + D.Items[i].AsJSON;
    end;
  JsonList := JsonList + ']';
end;


function IsReportId(const Value: string): Boolean;
var
  I: SizeInt;
  Ch: Char;
begin
  IsReportId := (Length(Value) >= REPORT_ID_MIN) and
    (Length(Value) <= REPORT_ID_MAX);
  if not IsReportId then
    Exit;
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    if not (((Ch >= 'A') and (Ch <= 'Z')) or
      ((Ch >= 'a') and (Ch <= 'z')) or
      ((Ch >= '0') and (Ch <= '9')) or
      (Ch = '_') or (Ch = '-')) then
      begin IsReportId := False; Exit; end;
  end;
  IsReportId := True;
end;

function IsLowerHexSha256(const Value: string): Boolean;
var
  I: SizeInt;
  Ch: Char;
begin
  IsLowerHexSha256 := Length(Value) = REPORT_SHA256_LEN;
  if not IsLowerHexSha256 then
    Exit;
  for I := 1 to Length(Value) do
  begin
    Ch := Value[I];
    if not (((Ch >= '0') and (Ch <= '9')) or
      ((Ch >= 'a') and (Ch <= 'f'))) then
      begin IsLowerHexSha256 := False; Exit; end;
  end;
  IsLowerHexSha256 := True;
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

    { Оригінал: sha256(canonical_json(plan без plan_sha256)). }
    Copy := Plan.Clone;
      TJSONObject(Copy).Delete('plan_sha256');
      Expected := Sha256String(CanonicalJson(Copy.AsJSON));
    Copy.Free;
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

    { Паритет із backend_guix.validate_plan: provenance перевіряється
      після дайджесту плану, але до будь-якого handoff. }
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
  Plan.Free;
end;


{ --- Еталонні перевірки source_report provenance --- }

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
    Digest := Sha256String(CanonicalJson(Plan.AsJSON));
    TJSONObject(Plan).Add('plan_sha256', Digest);
    BuildSelfTestPlan := Plan.AsJSON;
  Plan.Free;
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
    WriteLn('  отримано: ', FailCode);
    WriteLn('  очікувано: ', ExpectedCode);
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

  WriteLn('== Самотест provenance плану інсталяції ==');
  CheckPlanCode('коректний source_report приймається', GoodSource, '');
  CheckPlanCode('report_id з верхньою межею 80 символів приймається',
    MaxIdSource, '');
  CheckPlanCode('source_report є обов''язковим об''єктом', '', 'plan.provenance');
  CheckPlanCode('source_report відхиляє масив', '[]', 'plan.provenance');
  CheckPlanCode('report_id є обов''язковим',
    '{"sha256":"' + GoodSha + '"}', 'plan.report_id');
  CheckPlanCode('report_id мусить бути рядком',
    '{"report_id":1234567890123456,"sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id має щонайменше 16 символів',
    '{"report_id":"0123456789abcde","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id має не більше 80 символів',
    '{"report_id":"' + LongId + '","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('report_id допускає лише ASCII alnum, dash та underscore',
    '{"report_id":"0123456789abcde!","sha256":"' + GoodSha + '"}',
    'plan.report_id');
  CheckPlanCode('sha256 є обов''язковим',
    '{"report_id":"' + GoodId + '"}', 'plan.report_sha256');
  CheckPlanCode('sha256 мусить бути рядком',
    '{"report_id":"' + GoodId + '","sha256":123}',
    'plan.report_sha256');
  CheckPlanCode('sha256 має рівно 64 символи',
    '{"report_id":"' + GoodId + '","sha256":"' +
      StringOfChar('a', REPORT_SHA256_LEN - 1) + '"}',
    'plan.report_sha256');
  CheckPlanCode('sha256 має бути у нижньому регістрі',
    '{"report_id":"' + GoodId + '","sha256":"' + UpperSha + '"}',
    'plan.report_sha256');
  CheckPlanCode('sha256 містить лише hex-символи',
    '{"report_id":"' + GoodId + '","sha256":"' +
      StringOfChar('a', REPORT_SHA256_LEN - 1) + 'g"}',
    'plan.report_sha256');

  WriteLn('Перевірок: ', IntToStr(SelfChecks), ', провалів: ', IntToStr(SelfFailures));
  if SelfFailures <> 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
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
    WriteLn('Використання: wsm-validate-plan ПЛАН.json | --selftest');
    Halt(2);
  end;
  F := TStringList.Create;
    F.LoadFromFile(ParamStr(1));
    Validate(F.Text);
  F.Free;
  if FailCode = '' then
    WriteLn('OK')
  else
    WriteLn(FailCode + '|' + FailMsg);
end.
