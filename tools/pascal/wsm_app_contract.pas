{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вартовий єдиного інтерфейсу програм.

  Принцип системи: програма малює в TCellGrid (vy_app), а не у
  фреймбуфер. Модулі, що торкаються vy_frame, - це інфраструктура
  рендерингу; їхній перелік зафіксовано в app-frame-baseline.txt.

  Ця перевірка НЕ доводить, що всі програми вже під контрактом. Вона
  лише не дає списку вирости: новий модуль, який почне малювати повз
  решітку, завалить збірку.

  Використання: wsm-app-contract КАТАЛОГ_ДЖЕРЕЛ БАЗОВИЙ_ПЕРЕЛІК }

program wsm_app_contract;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring;

function UsesFrame(const Path: string): Boolean;
var
  F: TStringList;
  i: LongInt;
begin
  Result := False;
  F := TStringList.Create;
  try
    F.LoadFromFile(Path);
    for i := 0 to F.Count - 1 do
      if Pos('vy_frame', F[i]) > 0 then Exit(True);
  finally
    F.Free;
  end;
end;

var
  SR: TSearchRec;
  Base, Current: TStringList;
  Name: string;
  i, New_: LongInt;
begin
  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-app-contract КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК');
    Halt(2);
  end;

  Base := TStringList.Create;
  Current := TStringList.Create;
  try
    Base.LoadFromFile(ParamStr(2));
    Base.Sorted := True;

    if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + 'vy_*.pas', faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          Name := ChangeFileExt(SR.Name, '');
          if UsesFrame(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name) then
            Current.Add(Name);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;

    Current.Sort;
    New_ := 0;
    for i := 0 to Current.Count - 1 do
      if Base.IndexOf(Current[i]) < 0 then
      begin
        WriteLn('::error::', Current[i], ' малює повз TCellGrid - ',
          'програми мусять іти через vy_app, не через vy_frame');
        Inc(New_);
      end;

    WriteLn(Format('модулів із vy_frame: %d, у базовому переліку: %d, нових: %d',
      [Current.Count, Base.Count, New_]));
    if New_ > 0 then Halt(1);
  finally
    Base.Free; Current.Free;
  end;
end.
