{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Тест інсталятора: самоперевірка інваріантів і відтворення сценарію.

  --selftest          шість інваріантів доступності дій
  --replay <файл>     сценарій: кожен рядок задає стан і очікувану доступність
                      формат: крок|профіль|докази|диск|план|згода|команда|так|ні
                      порожній рядок і # — коментар }
program vy_installer_test;

{$MODE OBJFPC}{$H+}

uses
  SysUtils, Classes, vy_installer;

function BoolOf(const S: string): Boolean;
begin
  Result := (S = 'так') or (S = '1') or (S = 'true');
end;

function StepOf(const S: string): TStep;
begin
  if S = 'hardware'  then Result := stHardware
  else if S = 'profile'   then Result := stProfile
  else if S = 'target'    then Result := stTarget
  else if S = 'partition' then Result := stPartition
  else if S = 'consent'   then Result := stConsent
  else if S = 'execute'   then Result := stExecute
  else Result := stVerify;
end;

function RunReplay(const Path: string): LongInt;
var
  L: TStringList;
  i, Failures, Lines: LongInt;
  P: TStringList;
  I: TInstaller;
  Got, Want: Boolean;
begin
  Failures := 0;
  Lines := 0;
  L := TStringList.Create;
  P := TStringList.Create;
  try
    L.LoadFromFile(Path);
    for i := 0 to L.Count - 1 do
    begin
      if (Trim(L[i]) = '') or (L[i][1] = '#') then Continue;
      P.Clear;
      P.Delimiter := '|';
      P.StrictDelimiter := True;
      P.DelimitedText := L[i];
      if P.Count < 9 then
      begin
        Inc(Failures);
        WriteLn('FAIL рядок ', i + 1, ': очікується 9 полів, є ', P.Count);
        Continue;
      end;
      InitInstaller(I);
      I.Step := StepOf(Trim(P[0]));
      I.ProfileChosen := BoolOf(Trim(P[1]));
      I.ProfileProven := BoolOf(Trim(P[2]));
      I.DiskIdentified := BoolOf(Trim(P[3]));
      I.PlanValid := BoolOf(Trim(P[4]));
      I.ConsentGiven := BoolOf(Trim(P[5]));
      Want := BoolOf(Trim(P[7]));
      Got := Available(I, Trim(P[6]));
      Inc(Lines);
      if Got <> Want then
      begin
        Inc(Failures);
        WriteLn('FAIL рядок ', i + 1, ': ', Trim(P[6]),
                ' очікувалось ', Trim(P[7]), ', отримано ', Got);
      end;
    end;
  finally
    P.Free;
    L.Free;
  end;
  WriteLn('vy_installer replay: ', Lines, ' перевірок, ', Failures, ' збоїв');
  Result := Failures;
end;

begin
  if (ParamCount >= 1) and (ParamStr(1) = '--selftest') then
    Halt(SelfTest);
  if (ParamCount >= 2) and (ParamStr(1) = '--replay') then
    Halt(RunReplay(ParamStr(2)));
  WriteLn('usage: vy_installer_test --selftest | --replay <файл>');
  Halt(2);
end.
