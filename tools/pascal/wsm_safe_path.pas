{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порт _safe_relative_path_problem ╕з wsm_install/profile.py.

  В╕дкида╓ абсолютн╕, з траверсалом, неканон╕чн╕ й платформно-
  специф╕чн╕ шляхи. Це перев╕рка безпеки: шлях ╕з доказ╕в не ма╓
  виводити за меж╕ теки доказ╕в.

  Використання: wsm-safe-path ШЛЯХ [М╤ТКА] }

program wsm_safe_path;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes;

{ Поверта╓ порожн╕й рядок, якщо шлях безпечний, ╕накше - проблему. }
function SafePathProblem(const Raw, Label_: string): string;
var
  Parts: TStringList;
  i: LongInt;
  Part: string;
begin
  Result := '';

  if Raw = '' then
    Exit(Label_ + '/path is not a safe relative path: ''' + Raw + '''');

  { Зворотний слеш ╕ двокрапка - ознаки ╕ншо╖ платформи або диска. }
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
    WriteLn('Використання: wsm-safe-path ШЛЯХ [М╤ТКА]');
    Halt(2);
  end;
  if ParamCount >= 2 then
    WriteLn(SafePathProblem(ParamStr(1), ParamStr(2)))
  else
    WriteLn(SafePathProblem(ParamStr(1), 'path'));
end.
