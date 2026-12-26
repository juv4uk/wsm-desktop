{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт build_plan із wsm_install/plan.py - будівник плану установки.

  Нічого не зондує й не викликає: лише читає звіт про залізо й
  складає план. Відсутність доказів обладнання - не помилка, а
  звичайний стан, доки хтось реально не перевірив машину.

  Використання: wsm-build-plan ЗВІТ.json }

program wsm_build_plan;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser, wsm_canonical, bazar_sha256, cwstring;

const
  CRITICAL_REQUIRED: array[0..2] of string = ('boot-path', 'primary-display', 'input');
  USER_SELECTION_REQUIRED = 'storage-install-target';

var
  Blockers, Warnings: TStringList;

function GetS(D: TJSONData; const Path: string): string;
var
  C: TJSONData;
begin
  C := D.FindPath(Path);
  if (C = nil) or (C.JSONType = jtNull) then Exit('');
  Result := C.AsString;
end;

function IsCriticality(D: TJSONData; const Role: string): Boolean;
var
  C: TJSONData;
  i: LongInt;
begin
  C := D.FindPath('criticality');
  if (C = nil) or (C.JSONType <> jtArray) then Exit(False);
  for i := 0 to C.Count - 1 do
    if C.Items[i].AsString = Role then Exit(True);
  Result := False;
end;

function HasCriticalRequired(D: TJSONData): Boolean;
var
  i: LongInt;
begin
  for i := 0 to High(CRITICAL_REQUIRED) do
    if IsCriticality(D, CRITICAL_REQUIRED[i]) then Exit(True);
  Result := False;
end;

procedure AddUnique(List: TStringList; const S: string);
begin
  if List.IndexOf(S) < 0 then List.Add(S);
end;

function BuildPlan(const ReportText: string; const ReportBytes: TStringList): TJSONObject;
var
  Report, Devices, Dev, Tests, Arr, Env: TJSONData;
  JArr, JArr2: TJSONArray;
  Plan, Ready, Src, Backend, Exec, EnvObj, Sum, Item, Fw: TJSONObject;
  i, j, Idx: LongInt;
  Status, Message, Role: string;
  Missing: TStringList;
  Observed: array[0..2] of Boolean;
  k: LongInt;
begin
  Report := GetJSON(ReportText);
  try
    Devices := Report.FindPath('devices');

    { Доказів обладнання немає - це звичайний стан, не помилка. }
    AddUnique(Warnings, 'no verified hardware profile evidence for this machine; ' +
      'the plan remains diagnostic-only');

    { --- Блокери й попередження по пристроях --- }
    for i := 0 to Devices.Count - 1 do
    begin
      Dev := Devices.Items[i];
      Status := GetS(Dev, 'discovery_status');
      if HasCriticalRequired(Dev) and ((Status = 'unknown') or (Status = 'not-detected')) then
        Blockers.Add(GetS(Dev, 'device_id') + ': required critical device discovery is ' + Status);

      Fw := TJSONObject(Dev.FindPath('firmware'));
      if (Fw <> nil) and (GetS(Dev, 'firmware.requirement') = 'required') and
         ((GetS(Dev, 'firmware.runtime_status') = 'missing') or
          (GetS(Dev, 'firmware.runtime_status') = 'load-error')) then
      begin
        Message := GetS(Dev, 'device_id') + ': required runtime firmware is ' +
          GetS(Dev, 'firmware.runtime_status');
        if HasCriticalRequired(Dev) then Blockers.Add(Message)
        else AddUnique(Warnings, Message);
      end;

      if IsCriticality(Dev, 'network-installation') then
      begin
        Message := '';
        Tests := Dev.FindPath('functional_tests');
        if Tests <> nil then
          for j := 0 to Tests.Count - 1 do
          begin
            Role := GetS(Tests.Items[j], 'capability');
            if ((Role = 'network-link') or (Role = 'network-connectivity')) and
               (GetS(Tests.Items[j], 'status') = 'passed') then
              Message := 'ok';
          end;
        if Message = '' then
          AddUnique(Warnings, GetS(Dev, 'device_id') +
            ': network installation path is not functionally tested; ' +
            'offline installation may be required');
      end;
    end;

    { --- Попередження звіту --- }
    Arr := Report.FindPath('warnings');
    if (Arr <> nil) and (Arr.JSONType = jtArray) then
      for i := 0 to Arr.Count - 1 do
        AddUnique(Warnings, Arr.Items[i].AsString);

    { --- Покриття ролей --- }
    Missing := TStringList.Create;
    try
      for k := 0 to High(CRITICAL_REQUIRED) do
      begin
        Observed[k] := False;
        for i := 0 to Devices.Count - 1 do
          if IsCriticality(Devices.Items[i], CRITICAL_REQUIRED[k]) then
            Observed[k] := True;
        if not Observed[k] then Missing.Add(CRITICAL_REQUIRED[k]);
      end;
      Missing.Sort;
      for i := 0 to Missing.Count - 1 do
        AddUnique(Warnings, 'required role ''' + Missing[i] +
          ''' is not represented in the report; plan remains diagnostic-only');
    finally
      Missing.Free;
    end;

    AddUnique(Warnings, 'storage target is not selected by hardware discovery; ' +
      'explicit user selection and immediate identity revalidation are still required');

    { --- План --- }
    Plan := TJSONObject.Create;
    Plan.Add('plan_version', '0.1.0');
    Plan.Add('plan_mode', 'dry-run');
    Plan.Add('plan_status', 'diagnostic-only');

    Ready := TJSONObject.Create;
    Ready.Add('confirmable', False);
    Missing := TStringList.Create;
    try
      for k := 0 to High(CRITICAL_REQUIRED) do
        if not Observed[k] then Missing.Add(CRITICAL_REQUIRED[k]);
      Missing.Sort;
      JArr := TJSONArray.Create;
      for i := 0 to Missing.Count - 1 do JArr.Add(Missing[i]);
      Ready.Add('missing_required_roles', JArr);
      { role_coverage: відсортовані ключі }
      Sum := TJSONObject.Create;
      Missing.Sort;
      for i := 0 to Missing.Count - 1 do
        Sum.Add(Missing[i], 'not-collected');
      for k := 0 to High(CRITICAL_REQUIRED) do
        if Observed[k] then Sum.Add(CRITICAL_REQUIRED[k], 'observed');
      Ready.Add('role_coverage', Sum);
      JArr := TJSONArray.Create;
      JArr.Add(USER_SELECTION_REQUIRED);
      Ready.Add('required_user_actions', JArr);
    finally
      Missing.Free;
    end;
    Plan.Add('plan_readiness', Ready);

    Backend := TJSONObject.Create;
    Backend.Add('id', 'guix-system');
    Plan.Add('backend', Backend);
    Plan.Add('profile_evidence', TJSONNull.Create);

    Src := TJSONObject.Create;
    Src.Add('schema_version', GetS(Report, 'schema_version'));
    Src.Add('report_id', GetS(Report, 'report_id'));
    Src.Add('sha256', Sha256String(ReportBytes.Text));
    Plan.Add('source_report', Src);

    EnvObj := TJSONObject.Create;
    EnvObj.Add('architecture', GetS(Report, 'environment.architecture'));
    EnvObj.Add('kernel_release', GetS(Report, 'environment.kernel_release'));
    EnvObj.Add('boot_mode', GetS(Report, 'environment.boot_mode'));
    EnvObj.Add('virtualization', GetS(Report, 'environment.virtualization'));
    Plan.Add('environment', EnvObj);

    JArr := TJSONArray.Create;
    for i := 0 to Devices.Count - 1 do
    begin
      Dev := Devices.Items[i];
      Item := TJSONObject.Create;
      Item.Add('device_id', GetS(Dev, 'device_id'));
      Item.Add('category', GetS(Dev, 'category'));
      Sum := TJSONObject.Create;
      JArr.Add(Item);
      { criticality відсортована }
      Missing := TStringList.Create;
      try
        Env := Dev.FindPath('criticality');
        if (Env <> nil) and (Env.JSONType = jtArray) then
          for j := 0 to Env.Count - 1 do Missing.Add(Env.Items[j].AsString);
        Missing.Sort;
        EnvObj := TJSONObject.Create;
        JArr2 := TJSONArray.Create;
        for j := 0 to Missing.Count - 1 do JArr2.Add(Missing[j]);
        Item.Add('criticality', JArr2);
      finally
        Missing.Free;
      end;
      Item.Add('discovery_status', GetS(Dev, 'discovery_status'));
      Item.Add('driver_status', GetS(Dev, 'driver.status'));
      Item.Add('firmware_requirement', GetS(Dev, 'firmware.requirement'));
      Item.Add('firmware_runtime_status', GetS(Dev, 'firmware.runtime_status'));
      JArr2 := TJSONArray.Create;
      Tests := Dev.FindPath('functional_tests');
      if Tests <> nil then
        for j := 0 to Tests.Count - 1 do
        begin
          EnvObj := TJSONObject.Create;
          EnvObj.Add('capability', GetS(Tests.Items[j], 'capability'));
          EnvObj.Add('status', GetS(Tests.Items[j], 'status'));
          JArr2.Add(EnvObj);
        end;
      Item.Add('functional_tests', JArr2);
      JArr2 := TJSONArray.Create;
      Env := Dev.FindPath('evidence');
      if Env <> nil then
        for j := 0 to Env.Count - 1 do
        begin
          EnvObj := TJSONObject.Create;
          EnvObj.Add('json_pointer', Format('/devices/%d/evidence/%d', [i, j]));
          JArr2.Add(EnvObj);
        end;
      Item.Add('evidence_refs', JArr2);
      JArr2 := TJSONArray.Create;
      Tests := Dev.FindPath('functional_tests');
      if Tests <> nil then
        for j := 0 to Tests.Count - 1 do
        begin
          EnvObj := TJSONObject.Create;
          EnvObj.Add('json_pointer', Format('/devices/%d/functional_tests/%d', [i, j]));
          JArr2.Add(EnvObj);
        end;
      Item.Add('functional_test_refs', JArr2);
    end;
    Plan.Add('device_summary', JArr);

    JArr := TJSONArray.Create;
    for i := 0 to Warnings.Count - 1 do JArr.Add(Warnings[i]);
    Plan.Add('warnings', JArr);
    JArr := TJSONArray.Create;
    for i := 0 to Blockers.Count - 1 do JArr.Add(Blockers[i]);
    Plan.Add('blockers', JArr);

    Exec := TJSONObject.Create;
    Exec.Add('dry_run', True);
    Exec.Add('plan_confirmable', False);
    Exec.Add('mutations_authorized', False);
    Exec.Add('backend_invoked', False);
    Exec.Add('disk_access_performed', False);
    Plan.Add('execution', Exec);

    Plan.Add('plan_sha256', Sha256String(CanonicalJson(Plan.AsJSON)));
    Result := Plan;
  finally
    Report.Free;
  end;
end;

var
  F, Bytes: TStringList;
  P: TJSONObject;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-build-plan ЗВІТ.json');
    Halt(2);
  end;
  Blockers := TStringList.Create;
  Warnings := TStringList.Create;
  F := TStringList.Create;
  Bytes := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    Bytes.LoadFromFile(ParamStr(1));
    P := BuildPlan(F.Text, Bytes);
    try
      WriteLn(CanonicalJson(P.AsJSON));
    finally
      P.Free;
    end;
  finally
    F.Free; Bytes.Free; Blockers.Free; Warnings.Free;
  end;
end.
