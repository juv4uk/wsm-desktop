{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Контракт таблиці команд: сталі короткі рядки в масиві записів. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_cmd_std_shortstrings;

const
  CommandCount = 14;

type
  TStandardCommand = record
    Id: string[32];
    Spec: string[32];
    Caption: string[64];
    Action: LongInt;
    RibbonMenu: string[16];
    Order: LongInt;
    SeparatorBefore: Boolean;
  end;

const
  Std: array[0..CommandCount - 1] of TStandardCommand = (
    (Id: 'close'; Spec: 'alt+f4'; Caption: 'Закрити вікно'; Action: 1;
     RibbonMenu: 'Файл'; Order: 100; SeparatorBefore: True),
    (Id: 'zoom'; Spec: 'super+up'; Caption: 'Розгорнути'; Action: 2;
     RibbonMenu: 'Вікно'; Order: 10; SeparatorBefore: False),
    (Id: 'next-window'; Spec: 'alt+tab'; Caption: 'Наступне вікно'; Action: 3;
     RibbonMenu: 'Вікно'; Order: 20; SeparatorBefore: False),
    (Id: 'menu'; Spec: 'f10'; Caption: 'Меню'; Action: 4;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'dock'; Spec: 'super'; Caption: 'Док'; Action: 5;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'quit'; Spec: ''; Caption: 'Вийти'; Action: 6;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'attention'; Spec: 'ctrl+alt+del'; Caption: 'Увага...'; Action: 7;
     RibbonMenu: 'Вікно'; Order: 30; SeparatorBefore: True),
    (Id: 'task-manager'; Spec: 'ctrl+shift+esc'; Caption: 'Диспетчер завдань'; Action: 8;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'files'; Spec: 'super+e'; Caption: 'Командер'; Action: 9;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'screen'; Spec: ''; Caption: 'Екран'; Action: 10;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'settings'; Spec: ''; Caption: 'Налаштування'; Action: 11;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'home-view'; Spec: ''; Caption: 'Стіл на місце'; Action: 12;
     RibbonMenu: 'Вікно'; Order: 40; SeparatorBefore: False),
    (Id: 'dashboard'; Spec: ''; Caption: 'Щиток'; Action: 13;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'action-search'; Spec: 'ctrl+shift+p'; Caption: 'Знайти дію...'; Action: 14;
     RibbonMenu: 'Вікно'; Order: 50; SeparatorBefore: False)
  );

function StandardAt(Index: LongInt): TStandardCommand;
begin
  if (Index < 0) or (Index >= CommandCount) then
  begin
    StandardAt := Std[0];
    StandardAt.Action := -1;
    Exit;
  end;
  StandardAt := Std[Index];
end;

function StandardCaption(Index: LongInt): string;
var
  C: TStandardCommand;
begin
  if (Index < 0) or (Index >= CommandCount) then
    Exit('');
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
  if StandardCaption(0) <> 'Закрити вікно' then
    Halt(1);
  if StandardCaption(7) <> 'Диспетчер завдань' then
    Halt(2);
  if StandardCaption(CommandCount) <> '' then
    Halt(3);
end.
