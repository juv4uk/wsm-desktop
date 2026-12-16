{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт початку validate_plan із wsm_install/backend_guix.py.

  Перевіряє, що план — це підтверджений план версії 0.1.0 для
  одного бекенда, без блокерів. Повертає код і повідомлення першої
  ж невдачі або порожній код, якщо план прийнятний.

  Використання: wsm-validate-plan ПЛАН.json }

program wsm_validate_plan;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser;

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

procedure Validate(const Text: string);
var
  Plan, Backend, Blockers: TJSONData;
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
