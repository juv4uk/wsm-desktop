{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт _safe_relative_path_problem із wsm_install/profile.py.

  ÷ідкидає абсолютні, з траверсалом, неканонічні й платформно-
  специфічні шляхи. Це перевірка безпеки: шлях із доказів не має
  виводити за межі теки доказів.

  ÷икористання: wsm-safe-path ШЛЯХ [МІТКА] }

program wsm_safe_path;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, Classes;

{ Повертає порожній рядок, якщо шлях безпечний, інакше - проблему. }
function SafePathProblem(const Raw, Label_: string): string;
var
  Parts: TStringList;
  i: LongInt;
  Part: string;
begin
  Result := '';

  if Raw = '' then
    Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');

  { Зворотний слеш і двокрапка - ознаки іншої платформи або диска. }
  for i := 1 to Length(Raw) do
    if (Raw[i] = '\') or (Raw[i] = ':') then
      Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');

  { Абсолютний шлях. }
  if Raw[1] = '/' then
    Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');

  { Жодна частка не може бути порожньою, '.' чи '..'. }
  Parts := TStringList.Create;
  try
    Parts.Delimiter := '/';
    Parts.StrictDelimiter := True;
    Parts.DelimitedText := Raw;
    for i := 0 to Parts.Count - 1 do
    begin
      Part := Parts[i];
      if (Part = '') or (Part = '.') or (Part = '..') then
        Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');
    end;
  finally
    Parts.Free;
  end;
end;

begin
  if ParamCount < 1 then
  begin
    WriteLn('÷икористання: wsm-safe-path ШЛЯХ [МІТКА]');
    Halt(2);
  end;
  if ParamCount >= 2 then
    WriteLn(SafePathProblem(ParamStr(1), ParamStr(2)))
  else
    WriteLn(SafePathProblem(ParamStr(1), 'path'));
end.
