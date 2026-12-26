{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розгортання: план у команди bazar - БЕЗ виконання.

  Відповідник тієї частини guix_deploy.py, що складає команду. Тут
  нічого не запускається й не пишеться: програма лише друкує те, що
  треба буде виконати.

  Це навмисно. Друкувати - можна перевірити. Виконувати - не можна
  перевірити без справжнього диска.

  Використання: wsm-deploy-plan ПЛАН.json }

program wsm_deploy_plan;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser, cwstring;

function GetS(D: TJSONData; const Path: string): string;
var
  C: TJSONData;
begin
  C := D.FindPath(Path);
  if (C = nil) or (C.JSONType = jtNull) then Exit('');
  Result := C.AsString;
end;

function GetB(D: TJSONData; const Path: string): Boolean;
var
  C: TJSONData;
begin
  C := D.FindPath(Path);
  Result := (C <> nil) and (C.JSONType = jtBoolean) and C.AsBoolean;
end;

{ Повертає текст плану дій або відмову. }
function DeployPlan(const PlanText: string): string;
var
  P, Pkgs: TJSONData;
  Lines: TStringList;
  i: LongInt;
  Id, Sha: string;
begin
  P := GetJSON(PlanText);
  try
    Lines := TStringList.Create;
    try
      { Ті самі умови, що перевіряє validate_plan - але тут вони
        вирішують, чи взагалі щось друкувати. }
      if GetS(P, 'plan_status') <> 'confirmation-ready' then
        Exit('відмова: план не готовий до підтвердження (plan_status=' +
          GetS(P, 'plan_status') + ')');

      if not GetB(P, 'plan_readiness.confirmable') then
        Exit('відмова: план діагностичний, бракує вибору користувача');

      if GetS(P, 'plan_sha256') = '' then
        Exit('відмова: план без plan_sha256 - не можна підтвердити');

      if GetB(P, 'execution.mutations_authorized') then
        Exit('відмова: план уже несе дозвіл на зміни');

      Lines.Add('# План ' + GetS(P, 'plan_sha256'));
      Lines.Add('# Нічого не виконано. Це текст для ручного запуску.');
      Lines.Add('');

      Pkgs := P.FindPath('packages');
      if (Pkgs <> nil) and (Pkgs.JSONType = jtArray) and (Pkgs.Count > 0) then
      begin
        for i := 0 to Pkgs.Count - 1 do
        begin
          Id := GetS(Pkgs.Items[i], 'id');
          Sha := GetS(Pkgs.Items[i], 'sha256');
          if Sha <> '' then
            Lines.Add('bazar install ' + Id + '.nar --hash ' + Sha)
          else
            Lines.Add('bazar install ' + Id + '.nar');
        end;
      end
      else
        Lines.Add('# пакетів у плані немає');

      Result := Lines.Text;
    finally
      Lines.Free;
    end;
  finally
    P.Free;
  end;
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-deploy-plan ПЛАН.json');
    Halt(2);
  end;
  with TStringList.Create do
  try
    LoadFromFile(ParamStr(1));
    Write(DeployPlan(Text));
  finally
    Free;
  end;
end.
