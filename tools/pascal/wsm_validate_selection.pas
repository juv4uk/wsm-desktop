{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт validate_selection із wsm_install/backend_guix.py.

  Перевіряє, що вибір користувача (диск, ім'я хоста, обліковий
  запис, мітки, локаль, часовий пояс) входить у дозволені форми.
  Шаблони взяті з оригіналу, рядки 40-45.

  Використання: wsm-validate-selection ВИБІР.json }

program wsm_validate_selection;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser, cwstring;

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
  if (C = nil) or (C.JSONType = jtNull) then Exit('');
  Result := C.AsString;
end;

{ /dev/[a-zA-Z0-9][a-zA-Z0-9._-]* }
function IsDevice(const V: string): Boolean;
var
  i: LongInt;
  C: Char;
begin
  if Copy(V, 1, 5) <> '/dev/' then Exit(False);
  if Length(V) < 6 then Exit(False);
  for i := 6 to Length(V) do
  begin
    C := V[i];
    if i = 6 then
    begin
      if not (C in ['a'..'z', 'A'..'Z', '0'..'9']) then Exit(False);
    end
    else if not (C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-']) then
      Exit(False);
  end;
  Result := True;
end;

{ ^[a-z0-9]([a-z0-9-]⟨0,61⟩[a-z0-9])?$ }
function IsHostname(const V: string): Boolean;
var
  i: LongInt;
  C: Char;
begin
  if (Length(V) < 1) or (Length(V) > 63) then Exit(False);
  for i := 1 to Length(V) do
  begin
    C := V[i];
    if i = 1 then
    begin
      if not (C in ['a'..'z', '0'..'9']) then Exit(False);
    end
    else if i = Length(V) then
    begin
      if not (C in ['a'..'z', '0'..'9']) then Exit(False);
    end
    else if not (C in ['a'..'z', '0'..'9', '-']) then Exit(False);
  end;
  Result := True;
end;

{ ^[a-z_][a-z0-9_-]⟨0,31⟩$ }
function IsAccount(const V: string): Boolean;
var
  i: LongInt;
begin
  if (Length(V) < 1) or (Length(V) > 32) then Exit(False);
  if not (V[1] in ['a'..'z', '_']) then Exit(False);
  for i := 2 to Length(V) do
    if not (V[i] in ['a'..'z', '0'..'9', '_', '-']) then Exit(False);
  Result := True;
end;

{ ^[A-Za-z0-9._-]⟨1,16⟩$ }
function IsLabel(const V: string): Boolean;
var
  i: LongInt;
begin
  if (Length(V) < 1) or (Length(V) > 16) then Exit(False);
  for i := 1 to Length(V) do
    if not (V[i] in ['A'..'Z', 'a'..'z', '0'..'9', '.', '_', '-']) then Exit(False);
  Result := True;
end;

{ ^[a-z]⟨2,3⟩_[A-Z]⟨2⟩\.[A-Za-z0-9-]+$ }
function IsLocale(const V: string): Boolean;
var
  P, i, LangLen, RegionAt: LongInt;
begin
  P := Pos('_', V);
  if P < 3 then Exit(False);
  LangLen := P - 1;
  if (LangLen < 2) or (LangLen > 3) then Exit(False);
  for i := 1 to LangLen do
    if not (V[i] in ['a'..'z']) then Exit(False);
  RegionAt := P + 1;
  if Length(V) < RegionAt + 2 then Exit(False);
  for i := RegionAt to RegionAt + 1 do
    if not (V[i] in ['A'..'Z']) then Exit(False);
  if (Length(V) < RegionAt + 3) or (V[RegionAt + 2] <> '.') then Exit(False);
  if Length(V) = RegionAt + 2 then Exit(False);
  for i := RegionAt + 3 to Length(V) do
    if not (V[i] in ['A'..'Z', 'a'..'z', '0'..'9', '-']) then Exit(False);
  Result := True;
end;

{ ^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)*$ і жодна частка не "." чи ".." }
function IsTimezone(const V: string): Boolean;
var
  i: LongInt;
  Part: string;
  Parts: TStringList;
begin
  if (Length(V) < 1) or not (V[1] in ['A'..'Z', 'a'..'z']) then Exit(False);
  for i := 2 to Length(V) do
    if not (V[i] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '+', '-', '/']) then Exit(False);
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := V;
    for i := 0 to Parts.Count - 1 do
    begin
      Part := Parts[i];
      if (Part = '') or (Part = '.') or (Part = '..') then Exit(False);
      if not (Part[1] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '+', '-']) then Exit(False);
    end;
    Result := True;
  finally
    Parts.Free;
  end;
end;

procedure Validate(const Text: string);
var
  S, RootLabel, EfiLabel: string;
  Sel: TJSONData;
begin
  Sel := GetJSON(Text);
  try
    S := GetS(Sel, 'disk');
    Require(IsDevice(S), 'selection.disk',
      'target disk ''' + S + ''' is not a plain /dev path');
    if FailCode <> '' then Exit;

    S := GetS(Sel, 'hostname');
    Require(IsHostname(S), 'selection.hostname',
      'hostname ''' + S + ''' is not a valid hostname');
    if FailCode <> '' then Exit;

    S := GetS(Sel, 'username');
    Require(IsAccount(S), 'selection.username',
      'username ''' + S + ''' is not a valid account name');
    if FailCode <> '' then Exit;

    RootLabel := GetS(Sel, 'root_label');
    EfiLabel := GetS(Sel, 'efi_label');
    Require(IsLabel(RootLabel) and IsLabel(EfiLabel), 'selection.label',
      'filesystem labels must be 1-16 characters of letters, digits, dot, dash or underscore');
    if FailCode <> '' then Exit;

    Require(RootLabel <> EfiLabel, 'selection.label_collision',
      'root and EFI filesystem labels must differ');
    if FailCode <> '' then Exit;

    S := GetS(Sel, 'locale');
    Require(IsLocale(S), 'selection.locale',
      'locale ''' + S + ''' is not a valid locale name');
    if FailCode <> '' then Exit;

    S := GetS(Sel, 'timezone');
    Require(IsTimezone(S), 'selection.timezone',
      'timezone ''' + S + ''' is not a valid timezone name');
  finally
    Sel.Free;
  end;
end;

var
  F: TStringList;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: wsm-validate-selection ВИБІР.json');
    Halt(2);
  end;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    Validate(F.Text);
  finally
    F.Free;
  end;
  if FailCode = '' then WriteLn('OK') else WriteLn(FailCode + '|' + FailMsg);
end.
