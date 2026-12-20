{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розгортання: план у команди bazar - БЕЗ виконання.

  В╕дпов╕дник т╕╓╖ частини guix_deploy.py, що склада╓ команду. Тут
  н╕чого не запуска╓ться й не пишеться: програма лише друку╓ те, що
  треба буде виконати.

  Це навмисно. Друкувати - можна перев╕рити. Виконувати - не можна
  перев╕рити без справжнього диска.

  Використання: wsm-deploy-plan ПЛАН.json }

program wsm_deploy_plan;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, fpjson, jsonparser;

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

{ Поверта╓ текст плану д╕й або в╕дмову. }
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
      { Т╕ сам╕ умови, що перев╕ря╓ validate_plan - але тут вони
        вир╕шують, чи взагал╕ щось друкувати. }
      if GetS(P, 'plan_status') <> 'confirmation-ready' then
        Exit('в╕дмова: план не готовий до п╕дтвердження (plan_status=' +
          GetS(P, 'plan_status') + ')');

      if not GetB(P, 'plan_readiness.confirmable') then
        Exit('в╕дмова: план д╕агностичний, браку╓ вибору користувача');

      if GetS(P, 'plan_sha256') = '' then
        Exit('в╕дмова: план без plan_sha256 - не можна п╕дтвердити');

      if GetB(P, 'execution.mutations_authorized') then
        Exit('в╕дмова: план уже несе дозв╕л на зм╕ни');

      Lines.Add('# План ' + GetS(P, 'plan_sha256'));
      Lines.Add('# Н╕чого не виконано. Це текст для ручного запуску.');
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
        Lines.Add('# пакет╕в у план╕ нема╓');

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
