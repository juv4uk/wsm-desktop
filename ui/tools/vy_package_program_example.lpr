{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Приклад програми з пакета на FPC (#1702).

  Програма не тримає власного меню: пункти оголошені в її package.card, система
  реєструє їх під префіксом пакета (pkg.<id>.<команда>), а коли людина вибирає
  пункт, програма дістає ЛИШЕ ідентифікатор вибраної дії - без підпису,
  скорочення й стану. Некоректне оголошення відхиляється з поясненням.

  Запускати з кореня репозиторію: шлях до картки відносний.
}
program vy_package_program_example;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, cwstring, vy_card, vy_actions, vy_actions_package;

const
  CardPath = 'ui/packages/hodynnyk/package.card';

var
  Checks, Fails: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Fails);
  end;
end;

{ Без try..finally: у FPC mode винятків немає (#3413). Файл відкривається
  класичним Assign/Reset і закривається після циклу; TextFile у FPC mode
  називається Text. }
function ReadText(const Name: string; out Text: string): Boolean;
var
  F: Text;
  Line: string;
begin
  Text := '';
  Result := False;
  if not FileExists(Name) then
    Exit;
  Assign(F, Name);
  Reset(F);
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    Text := Text + Line + #10;
  end;
  Close(F);
  Result := True;
end;

var
  CardText, Error, SelectedId, Reason: string;
  Card: TCard;
  Registry: TActionRegistry;
  Err: TActionError;
  Ok: Boolean;

begin
  Checks := 0;
  Fails := 0;

  WriteLn('== Картка пакета ==');
  Check('картка Годинника читається з дерева', ReadText(CardPath, CardText));
  Check('картка розбирається', CardParse(CardText, Card, Error));

  ActionRegistryInit(Registry);
  Check('система реєструє пункти меню під префіксом пакета',
    CardMenuActionsRegister(Registry, Card, Err));
  Check('у реєстрі є дія пакета',
    ActionRegistryFindId(Registry, 'pkg.hodynnyk.show.digital') >= 0);

  WriteLn('== Вибір пункту меню ==');
  Ok := PackageSelectedActionId(Registry, Card.Id, 'pkg.hodynnyk.show.digital',
    SelectedId, Err);
  Check('програма отримує вибір', Ok and (Err = ''));
  Check('і саме ідентифікатор, а не специфікацію', Ok and (SelectedId = 'show.digital'));
  if Ok then
    WriteLn('  вибір: ', SelectedId);

  Ok := PackageSelectedActionId(Registry, Card.Id, 'pkg.hodynnyk.window.close',
    SelectedId, Err);
  Check('другий пункт тієї самої картки теж доходить', Ok and (SelectedId = 'window.close'));

  Ok := PackageSelectedActionId(Registry, Card.Id, 'pkg.other.show.digital',
    SelectedId, Err);
  Check('чужий пакет не віддається', (not Ok) and (SelectedId = '') and (Err <> ''));
  Check('і пояснення називає пакет', (not Ok) and (Pos('не належить', Err) > 0));

  Ok := PackageSelectedActionId(Registry, Card.Id, 'pkg.hodynnyk.nope',
    SelectedId, Err);
  Check('неоголошена дія не віддається', (not Ok) and (Pos('реєстр', Err) > 0));

  Ok := PackageSelectedActionId(Registry, Card.Id, '', SelectedId, Err);
  Check('порожній вибір відхиляється', (not Ok) and (Err <> ''));

  WriteLn('== Некоректне оголошення ==');
  { Пункт картки забирає системну клавішу - це відмова з поясненням, а не
    мовчазне відкидання. }
  Ok := CardParse('card=1' + #10 + 'id=notes' + #10 + 'version=1.0' + #10 +
    'title=Нотатки' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 +
    'icon=i' + #10 + 'menu.1.title=Ф' + #10 +
    'menu.1.item.1=Закрити|Alt+F4|close' + #10, Card, Error);
  Check('картка з системною клавішею розбирається', Ok);
  ActionRegistryInit(Registry);
  Ok := CardMenuActionsRegister(Registry, Card, Err);
  Reason := Err;
  Check('таке оголошення відхиляється', not Ok);
  Check('і пояснення є', Reason <> '');
  if Reason <> '' then
    WriteLn('  причина: ', Reason);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
