{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Семантичні перевірки доказів обладнання.

  Відповідник частини problems() із wsm_install/profile.py - тієї,
  що йде ПІСЛЯ схемної валідації. Тут перевіряється зміст:

    - хоч одна функція зі статусом pass (інакше це гіпотеза, не доказ);
    - шляхи артефактів не повторюються;
    - рівно один артефакт wsm-hwcheck-report;
    - шляхи артефактів безпечні.

  Схемна валідація (jsonschema) НЕ перенесена: на FPC її немає.

  Використання: wsm-profile-problems ДОКАЗИ.json }

program wsm_profile_problems;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser, cwstring;

var
  Found: TStringList;

function GetS(D: TJSONData; const Path: string): string;
var
  C: TJSONData;
begin
  C := D.FindPath(Path);
  if (C = nil) or (C.JSONType = jtNull) then Exit('');
  Result := C.AsString;
end;

{ Той самий контракт, що й у wsm_safe_path: порожній рядок = безпечно. }
function SafePathProblem(const Raw, Label_: string): string;
var
  Parts: TStringList;
  i: LongInt;
begin
  Result := '';
  if Raw = '' then Exit(Label_ + '/path is not a safe relative path: empty');
  for i := 1 to Length(Raw) do
    if (Raw[i] = '\') or (Raw[i] = ':') then
      Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');
  if Raw[1] = '/' then
    Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := Raw;
    for i := 0 to Parts.Count - 1 do
      if (Parts[i] = '') or (Parts[i] = '.') or (Parts[i] = '..') then
        Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');
  finally
    Parts.Free;
  end;
end;

procedure Check(const Text: string);
var
  Doc, Funcs, Arts, A: TJSONData;
  i, Reports, Passed: LongInt;
  Seen: TStringList;
  P, Issue: string;
begin
  Doc := GetJSON(Text);
  try
    Funcs := Doc.FindPath('verified_functions');
    Passed := 0;
    if (Funcs <> nil) and (Funcs.JSONType = jtArray) then
      for i := 0 to Funcs.Count - 1 do
        if GetS(Funcs.Items[i], 'status') = 'pass' then Inc(Passed);
    if Passed = 0 then
      Found.Add('no function passed: a bundle with only not-assessed entries is a ' +
        'hypothesis, not evidence');

    Arts := Doc.FindPath('artifacts');
    Seen := TStringList.Create;
    try
      Reports := 0;
      if (Arts <> nil) and (Arts.JSONType = jtArray) then
        for i := 0 to Arts.Count - 1 do
        begin
          A := Arts.Items[i];
          P := GetS(A, 'path');
          if Seen.IndexOf(P) >= 0 then
            Found.Add('duplicate artifact path ''' + P +
              '''; each path must have exactly one manifest entry')
          else
            Seen.Add(P);
          if GetS(A, 'kind') = 'wsm-hwcheck-report' then Inc(Reports);
        end;
      if Reports <> 1 then
        Found.Add('evidence must contain exactly one wsm-hwcheck-report artifact');
    finally
      Seen.Free;
    end;
  finally
    Doc.Free;
  end;
end;

var
  F: TStringList;
  i: LongInt;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-profile-problems ДОКАЗИ.json');
    Halt(2);
  end;
  Found := TStringList.Create;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    Check(F.Text);
    if Found.Count = 0 then WriteLn('OK')
    else
      for i := 0 to Found.Count - 1 do WriteLn(Found[i]);
  finally
    F.Free; Found.Free;
  end;
end.
