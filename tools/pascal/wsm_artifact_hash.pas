{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевірка байтів доказів обладнання.

  Відповідник _file_sha256_problem із wsm_install/profile.py:
  шлях мусить бути безпечним, не проходити крізь символьне
  посилання, лишатися під коренем - і хеш файлу мусить збігатися з
  тим, що записаний у маніфесті.

  Це та перевірка, без якої "доказ" - лише обіцянка: вона звіряє
  маніфест із справжніми байтами.

  Використання: wsm-artifact-hash ДОКАЗИ.json КОРІНЬ }

program wsm_artifact_hash;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, BaseUnix, fpjson, jsonparser, bazar_sha256, cwstring;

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

{ Символьне посилання? lstat не йде за ним. }
function IsSymlink(const P: string): Boolean;
var
  St: stat;
begin
  Result := False;
  if fpLstat(P, St) = 0 then
    Result := fpS_ISLNK(St.st_mode);
end;

function FileSha256(const P: string): string;
var
  FS: TFileStream;
begin
  Result := '';
  FS := TFileStream.Create(P, fmOpenRead or fmShareDenyNone);
  try
    Result := Sha256Stream(FS);
  finally
    FS.Free;
  end;
end;

procedure Verify(const DocText, Root: string);
var
  Doc, Arts: TJSONData;
  i: LongInt;
  RootReal, Candidate, Resolved, Rel, Expected, Actual: string;
  Parts: TStringList;
  j: LongInt;
begin
  RootReal := ExcludeTrailingPathDelimiter(ExpandFileName(Root));

  if IsSymlink(Root) then
  begin
    Found.Add('evidence directory must not be a symbolic link');
    Exit;
  end;
  if not DirectoryExists(RootReal) then
  begin
    Found.Add('evidence root is not a directory');
    Exit;
  end;

  Doc := GetJSON(DocText);
  try
    Arts := Doc.FindPath('artifacts');
    if (Arts = nil) or (Arts.JSONType <> jtArray) then Exit;
    for i := 0 to Arts.Count - 1 do
    begin
      Rel := GetS(Arts.Items[i], 'path');
      Expected := GetS(Arts.Items[i], 'sha256');

      { Безпека шляху. }
      if SafePathProblem(Rel, 'artifacts/' + IntToStr(i)) <> '' then
      begin
        Found.Add(SafePathProblem(Rel, 'artifacts/' + IntToStr(i)));
        Continue;
      end;

      { Жодна частка не має бути символьним посиланням. }
      Candidate := RootReal;
      Parts := TStringList.Create;
      try
        Parts.Delimiter := '/';
        Parts.StrictDelimiter := True;
        Parts.DelimitedText := Rel;
        for j := 0 to Parts.Count - 1 do
        begin
          Candidate := Candidate + PathDelim + Parts[j];
          if IsSymlink(Candidate) then
          begin
            Found.Add('artifacts/' + IntToStr(i) + '/path must not traverse a symbolic link');
            Candidate := '';
            Break;
          end;
        end;
      finally
        Parts.Free;
      end;
      if Candidate = '' then Continue;

      { Фінальна перевірка, як resolve(strict=True) + relative_to(root)
        в оригіналі: розв'язаний шлях мусить лишитися під коренем. }
      Resolved := ExpandFileName(Candidate);
      if (Resolved <> RootReal) and
         (Copy(Resolved, 1, Length(RootReal) + 1) <> RootReal + PathDelim) then
      begin
        Found.Add('artifacts/' + IntToStr(i) + '/path resolves outside the evidence root');
        Continue;
      end;

      if not FileExists(Candidate) then
      begin
        Found.Add('artifacts/' + IntToStr(i) + ' is missing on disk');
        Continue;
      end;

      Actual := FileSha256(Candidate);
      if Actual <> Expected then
        Found.Add('artifacts/' + IntToStr(i) + ' sha256 mismatch: manifest ''' +
          Expected + ''' but file is ''' + Actual + '''');
    end;
  finally
    Doc.Free;
  end;
end;

var
  F: TStringList;
  i: LongInt;
begin
  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-artifact-hash ДОКАЗИ.json КОРІНЬ');
    Halt(2);
  end;
  Found := TStringList.Create;
  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    Verify(F.Text, ParamStr(2));
    if Found.Count = 0 then WriteLn('OK')
    else
      for i := 0 to Found.Count - 1 do WriteLn(Found[i]);
  finally
    F.Free; Found.Free;
  end;
end.
