{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевірка спрощеного StandardAt: один запис формується за індексом.
  ASCII-ідентифікатор і клавіша залишаються короткими рядками; українські
  підписи та назви меню — UTF-8 AnsiString, як у виробничому vy_cmd.
  Не повертаємося до статичного масиву записів із керованими рядками. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_cmd_std_shortstrings;

const
  CommandCount = 14;

type
  TStandardCommand = record
    Id: string[32];
    Spec: string[32];
    Caption: string;
    Action: LongInt;
    RibbonMenu: string;
    Order: LongInt;
    SeparatorBefore: Boolean;
  end;

function StandardAt(Index: LongInt): TStandardCommand;
begin
  StandardAt.Id := '';
  StandardAt.Spec := '';
  StandardAt.Caption := '';
  StandardAt.Action := -1;
  StandardAt.RibbonMenu := '';
  StandardAt.Order := 0;
  StandardAt.SeparatorBefore := False;
  case Index of
    0:
      begin
        StandardAt.Id := 'close';
        StandardAt.Spec := 'alt+f4';
        StandardAt.Caption := 'Закрити вікно';
        StandardAt.Action := 0;
        StandardAt.RibbonMenu := 'Файл';
        StandardAt.Order := 100;
        StandardAt.SeparatorBefore := True;
      end;
    1:
      begin
        StandardAt.Id := 'zoom';
        StandardAt.Spec := 'super+up';
        StandardAt.Caption := 'Розгорнути';
        StandardAt.Action := 1;
        StandardAt.RibbonMenu := 'Вікно';
        StandardAt.Order := 10;
      end;
    2:
      begin
        StandardAt.Id := 'next-window';
        StandardAt.Spec := 'alt+tab';
        StandardAt.Caption := 'Наступне вікно';
        StandardAt.Action := 2;
        StandardAt.RibbonMenu := 'Вікно';
        StandardAt.Order := 20;
      end;
    3:
      begin
        StandardAt.Id := 'menu';
        StandardAt.Spec := 'f10';
        StandardAt.Caption := 'Меню';
        StandardAt.Action := 3;
      end;
    4:
      begin
        StandardAt.Id := 'dock';
        StandardAt.Spec := 'super';
        StandardAt.Caption := 'Док';
        StandardAt.Action := 4;
      end;
    5:
      begin
        StandardAt.Id := 'quit';
        StandardAt.Caption := 'Вийти';
        StandardAt.Action := 5;
      end;
    6:
      begin
        StandardAt.Id := 'attention';
        StandardAt.Spec := 'ctrl+alt+del';
        StandardAt.Caption := 'Увага...';
        StandardAt.Action := 6;
        StandardAt.RibbonMenu := 'Вікно';
        StandardAt.Order := 30;
        StandardAt.SeparatorBefore := True;
      end;
    7:
      begin
        StandardAt.Id := 'task-manager';
        StandardAt.Spec := 'ctrl+shift+esc';
        StandardAt.Caption := 'Диспетчер завдань';
        StandardAt.Action := 7;
      end;
    8:
      begin
        StandardAt.Id := 'files';
        StandardAt.Spec := 'super+e';
        StandardAt.Caption := 'Командер';
        StandardAt.Action := 8;
      end;
    9:
      begin
        StandardAt.Id := 'screen';
        StandardAt.Caption := 'Екран';
        StandardAt.Action := 9;
      end;
    10:
      begin
        StandardAt.Id := 'settings';
        StandardAt.Caption := 'Налаштування';
        StandardAt.Action := 10;
      end;
    11:
      begin
        StandardAt.Id := 'home-view';
        StandardAt.Caption := 'Стіл на місце';
        StandardAt.Action := 11;
        StandardAt.RibbonMenu := 'Вікно';
        StandardAt.Order := 40;
      end;
    12:
      begin
        StandardAt.Id := 'dashboard';
        StandardAt.Caption := 'Щиток';
        StandardAt.Action := 12;
      end;
    13:
      begin
        StandardAt.Id := 'action-search';
        StandardAt.Spec := 'ctrl+shift+p';
        StandardAt.Caption := 'Знайти дію...';
        StandardAt.Action := 13;
        StandardAt.RibbonMenu := 'Вікно';
        StandardAt.Order := 50;
      end;
  end;
end;

function StandardCaption(Index: LongInt): string;
var
  C: TStandardCommand;
begin
  if (Index < 0) or (Index >= CommandCount) then
  begin
    StandardCaption := '';
    Exit;
  end;
  C := StandardAt(Index);
  StandardCaption := C.Caption;
end;

var
  I: LongInt;
  C: TStandardCommand;
begin
  for I := 0 to CommandCount - 1 do
  begin
    C := StandardAt(I);
    Write(C.Id, '|');
    Write(C.Spec, '|');
    Write(C.Caption, '|');
    Write(C.Action, '|');
    Write(C.RibbonMenu, '|');
    Write(C.Order, '|');
    if C.SeparatorBefore then
      Write('1')
    else
      Write('0');
    WriteLn;
  end;
  { Вимірюємо байтову довжину UTF-8, не порівнюючи різні мітки codepage:
    повний вміст усіх підписів уже звіряється побайтно через stdout. }
  if Length(StandardCaption(0)) <> 25 then
    Halt(1);
  if Length(StandardCaption(7)) <> 33 then
    Halt(2);
  if StandardCaption(CommandCount) <> '' then
    Halt(3);
end.
