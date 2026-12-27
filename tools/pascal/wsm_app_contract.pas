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

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring;

function IsUnitChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

{ Чи згадує рядок саме юніт vy_frame. Назва мусить кінчатися межею слова:
  vy_frametime малює через решітку, а не повз неї, і його сюди не рахуємо. }
function LineUsesFrame(const S: string): Boolean;
var
  P, E: LongInt;
  Rest: string;
begin
  Result := False;
  Rest := S;
  P := Pos('vy_frame', Rest);
  while P > 0 do
  begin
    E := P + Length('vy_frame');
    if ((P = 1) or not IsUnitChar(Rest[P - 1])) and
       ((E > Length(Rest)) or not IsUnitChar(Rest[E])) then
    begin
      Result := True;
      Exit;
    end;
    Rest := Copy(Rest, P + 1, MaxInt);
    P := Pos('vy_frame', Rest);
  end;
end;

function UsesFrame(const Path: string): Boolean;
var
  F: TStringList;
  i: LongInt;
begin
  Result := False;
  F := TStringList.Create;
    F.LoadFromFile(Path);
    for i := 0 to F.Count - 1 do
      if LineUsesFrame(F[i]) then
      begin
        Result := True;
        Break;
      end;
  F.Free;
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
    Base.LoadFromFile(ParamStr(2));
    Base.Sorted := True;

    if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + 'vy_*.pas', faAnyFile, SR) = 0 then
    begin
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          Name := ChangeFileExt(SR.Name, '');
          if UsesFrame(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name) then
            Current.Add(Name);
        end;
      until FindNext(SR) <> 0;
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
  Base.Free; Current.Free;
  if New_ > 0 then Halt(1);
end.
