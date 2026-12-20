{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт slug_matches_directory ╕з wsm_install/profile.py.

  Перев╕ря╓, що slug у документ╕ доказ╕в зб╕га╓ться з╕ шляхом теки
  в╕дносно кореня проф╕л╕в. Розб╕жн╕сть означа╓, що докази лежать
  не там, де кажуть.

  Використання: wsm-profile-slug ДОКУМЕНТ.json ТЕКА КОР╤НЬ }

program wsm_profile_slug;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, fpjson, jsonparser;

function RealPath(const P: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(ExpandFileName(P));
end;

{ Чи лежить A п╕д B (обидва вже розв'язан╕). }
function IsUnder(const A, B: string): Boolean;
begin
  Result := (A = B) or (Copy(A, 1, Length(B) + 1) = B + PathDelim);
end;

function Check(const DocText, Dir, Root: string): string;
var
  Doc: TJSONData;
  Slug, RealDir, RealRoot, Expected, Tail: string;
  i: LongInt;
begin
  Result := '';
  RealDir := RealPath(Dir);
  RealRoot := RealPath(Root);

  { Ориг╕нал виклика╓ resolve(strict=True) - не╕снуюча тека це в╕дмова. }
  if not DirectoryExists(RealDir) then
    Exit('evidence directory is outside the profiles root: no such directory');

  if not IsUnder(RealDir, RealRoot) then
    Exit('evidence directory is outside the profiles root');

  if RealDir = RealRoot then
    Expected := ''
  else
  begin
    Tail := Copy(RealDir, Length(RealRoot) + 2, MaxInt);
    { posix-форма: слеш уперед }
    for i := 1 to Length(Tail) do
      if Tail[i] = PathDelim then Tail[i] := '/';
    Expected := Tail;
  end;

  Doc := GetJSON(DocText);
  try
    Slug := Doc.FindPath('profile.slug').AsString;
  finally
    Doc.Free;
  end;

  if Slug <> Expected then
    Result := 'slug ''' + Slug + ''' does not match the directory ''' + Expected + '''';
end;

var
  F: TStringList;
begin
  if ParamCount < 3 then
  begin
    WriteLn('Використання: wsm-profile-slug ДОКУМЕНТ.json ТЕКА КОР╤НЬ');
    Halt(2);
  end;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    WriteLn(Check(F.Text, ParamStr(2), ParamStr(3)));
  finally
    F.Free;
  end;
end.
