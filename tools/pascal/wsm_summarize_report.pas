{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт summarize_report із wsm_install/plan.py.

  Будує текстовий підсумок звіту про залізо. Еталони - вивід
  справжнього Python на фікстурах tests/fixtures/hardware/.

  Використання: wsm-summarize-report ЗВІТ.json }

program wsm_summarize_report;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser, cwstring;

function S(D: TJSONData; const Path: string): string;
var
  C: TJSONData;
begin
  C := D.FindPath(Path);
  if (C = nil) or (C.JSONType = jtNull) then
    Exit('');
  Result := C.AsString;
end;

function Dflt(const V, Fallback: string): string;
begin
  if V = '' then Result := Fallback else Result := V;
end;

function Summarize(const Text: string): string;
var
  R, Devices, Dev, Tests, Ev, Identity: TJSONData;
  Lines: TStringList;
  i, j, Discovered, Unknown: LongInt;
  TestStr, Label_, Prov, Status: string;
begin
  R := GetJSON(Text);
  try
    Lines := TStringList.Create;
    try
      Devices := R.FindPath('devices');
      Discovered := 0;
      Unknown := 0;
      if Devices <> nil then
        for i := 0 to Devices.Count - 1 do
        begin
          Status := S(Devices.Items[i], 'discovery_status');
          if Status = 'discovered' then Inc(Discovered);
          if Status = 'unknown' then Inc(Unknown);
        end;

      Lines.Add('WSM hardware preflight - report ' + S(R, 'report_id'));
      Lines.Add('Schema: ' + S(R, 'schema_version') +
        ' | collected: ' + S(R, 'collected_at'));
      Lines.Add('Environment: ' + S(R, 'environment.architecture') +
        ' | kernel ' + S(R, 'environment.kernel_release') +
        ' | boot ' + S(R, 'environment.boot_mode') +
        ' | virtualization ' + S(R, 'environment.virtualization'));
      Lines.Add(Format('Devices: %d total, %d discovered, %d unknown',
        [Devices.Count, Discovered, Unknown]));

      for i := 0 to Devices.Count - 1 do
      begin
        Dev := Devices.Items[i];
        Identity := Dev.FindPath('identity');
        Label_ := '';
        if Identity <> nil then
          Label_ := Dflt(S(Identity, 'model'), S(Identity, 'manufacturer'));
        if Label_ = '' then
          Label_ := S(Dev, 'device_id');

        TestStr := '';
        Tests := Dev.FindPath('functional_tests');
        if Tests <> nil then
          for j := 0 to Tests.Count - 1 do
          begin
            if TestStr <> '' then TestStr := TestStr + ', ';
            TestStr := TestStr + S(Tests.Items[j], 'capability') + '=' +
              S(Tests.Items[j], 'status');
          end;
        if TestStr = '' then TestStr := 'none';

        Prov := 'source=unknown';
        Ev := Dev.FindPath('evidence');
        if (Ev <> nil) and (Ev.Count > 0) then
          Prov := 'source=' + S(Ev.Items[0], 'source') + ' @ ' +
            S(Ev.Items[0], 'observed_at') + ' (' +
            S(Ev.Items[0], 'confidence') + ')';

        Lines.Add('- ' + S(Dev, 'category') + ': ' + Label_ +
          '; discovery=' + S(Dev, 'discovery_status') +
          '; driver=' + S(Dev, 'driver.status') +
          '; firmware=' + S(Dev, 'firmware.runtime_status') +
          '; tests=[' + TestStr + ']; ' + Prov);
      end;

      R.FindPath('warnings');
      if (R.FindPath('warnings') <> nil) and (R.FindPath('warnings').Count > 0) then
      begin
        TestStr := '';
        for j := 0 to R.FindPath('warnings').Count - 1 do
        begin
          if TestStr <> '' then TestStr := TestStr + '; ';
          TestStr := TestStr + R.FindPath('warnings').Items[j].AsString;
        end;
        Lines.Add('Report warnings: ' + TestStr);
      end;

      Result := Lines.Text;
      { TStringList.Text додає кінцевий перевід рядка - прибираємо. }
      while (Length(Result) > 0) and (Result[Length(Result)] = #10) do
        SetLength(Result, Length(Result) - 1);
    finally
      Lines.Free;
    end;
  finally
    R.Free;
  end;
end;

var
  F: TStringList;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-summarize-report ЗВІТ.json');
    Halt(2);
  end;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    WriteLn(Summarize(F.Text));
  finally
    F.Free;
  end;
end.
