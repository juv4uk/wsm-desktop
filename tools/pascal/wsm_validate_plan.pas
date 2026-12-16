{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт початку validate_plan із wsm_install/backend_guix.py.

  Перевіряє, що план — це підтверджений план версії 0.1.0 для
  одного бекенда, без блокерів. Повертає код і повідомлення першої
  ж невдачі або порожній код, якщо план прийнятний.

  Використання: wsm-validate-plan ПЛАН.json }

program wsm_validate_plan;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser, wsm_canonical, bazar_sha256;

const
  BACKEND_ID = 'guix';
  PLAN_VERSION = '0.1.0';

var
  FailCode: string = '';
  FailMsg: string = '';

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

procedure Validate(const Text: string);
var
  Plan, Backend, Blockers, Readiness, Roles, Actions, Exec, Copy: TJSONData;
  Expected: string;
  i: LongInt;
  List: string;
begin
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

    { Оригінал: sha256(canonical_json(plan без plan_sha256)). }
    Copy := Plan.Clone;
    try
      TJSONObject(Copy).Delete('plan_sha256');
      Expected := Sha256String(CanonicalJson(Copy.AsJSON));
    finally
      Copy.Free;
    end;
    Require(GetS(Plan, 'plan_sha256') = Expected, 'plan.digest_mismatch',
      'plan contents do not match plan_sha256; refusing stale or modified plan data');
  finally
    Plan.Free;
  end;
end;

var
  F: TStringList;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-validate-plan ПЛАН.json');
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
