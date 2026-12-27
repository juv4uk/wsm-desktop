{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Реєстр команд зі стандартним набором (віха M2, #948).

  Принцип "сімейства" (docs/UI-SYSTEM.md, розділ 2): стандартна дія має в усіх
  програм одну назву й одну клавішу. Тому реєстр ПЕРЕВІРЯЄ при реєстрації:
    * стандартна команда приймає лише свою стандартну клавішу;
    * клавіша, зайнята іншою командою або зарезервована за стандартною,
      відхиляється;
    * ту саму команду двічі зареєструвати не можна.
  Відмова це текст помилки, а не падіння.

  Одна таблиця (#1699). Назва, клавіша, підпис і місце в стрічці стандартної
  команди лежать в одному записі `Std`. Другої такої таблиці в UI немає:
  стрічка вікна (vy_app) бере пункти звідси, реєстр бере звідси клавіші, а
  проєкція в модель дій (vy_actions_desk) - підписи й скорочення. Додати
  стандартну команду означає дописати один рядок тут.
}
unit vy_cmd;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_events;

const
  CmdMax = 32;

  { Два сталі меню стрічки вікна, у яких живуть стандартні команди. }
  StdRibbonFile = 'Файл';
  StdRibbonWindow = 'Вікно';

type
  TCommand = record
    Id: string;
    Key, Mods: LongInt;
    Action: LongInt;   { вбудована дія cmXxx або -1 для команди програми }
  end;

  TCmdRegistry = record
    Count: LongInt;
    Cmd: array[0..CmdMax - 1] of TCommand;
  end;

  { Один стандартний запис: усе про команду в одному місці.
    Індекс запису збігається з cmXxx із vy_events, тож `Action` завжди
    дорівнює індексові; поле лишається явним, щоб таблицю читали без
    посилань на порядок. }
  TStandardCommand = record
    Id: string;              { 'close', 'zoom', ... }
    Spec: string;            { клавіша для реєстру: 'alt+f4'; '' - клавіші немає }
    Caption: string;         { підпис у стрічці, моделі дій і пошуку }
    Action: LongInt;         { cmXxx }
    RibbonMenu: string;      { 'Файл'/'Вікно'; '' - пункту в стрічці немає }
    Order: LongInt;          { порядок пункту в меню стрічки }
    SeparatorBefore: Boolean; { пункт відкриває власну групу }
  end;

{ Стандартний набір: 'close' alt+f4, 'zoom' super+up, 'next-window' alt+tab, 'menu' f10,
  'dock' super ("вишня"); 'quit' клавіші не має (меню "Файл", вікно "Увага"). }
{ Затверджена таблиця сполучень програм (власник, 2026-12-14): програма не має власних,
  вона лише ставить у підказку пункту меню одне з цих. }
function AppSpecApproved(Key, Mods: LongInt): Boolean;
function StandardCount: LongInt;
function StandardAt(Index: LongInt): TStandardCommand;
function StandardIndex(const Id: string): LongInt;   { -1, якщо не стандартна }
function StandardSpec(Index: LongInt): string;
function StandardId(Index: LongInt): string;
function StandardCaption(Index: LongInt): string;
{ Підказка клавіші для стрічки: 'alt+f4' -> 'Alt+F4', '' якщо клавіші немає. }
function StandardHintText(Index: LongInt): string;
function StandardActionCode(Index: LongInt): LongInt;

{ Скільки стандартних пунктів у меню стрічки та який стандартний запис
  стоїть на місці K. Пункти йдуть за Order, як їх показує стрічка. }
function StandardRibbonCount(const Menu: string): LongInt;
function StandardRibbonItem(const Menu: string; K: LongInt): LongInt;

procedure RegInit(var R: TCmdRegistry);
{ '' якщо прийнято, інакше причина відмови. }
function RegisterCommand(var R: TCmdRegistry; const Id, Spec: string): string;
procedure RegisterStandard(var R: TCmdRegistry);
{ Індекс команди за клавішею або -1. }
function RegFind(const R: TCmdRegistry; Key, Mods: LongInt): LongInt;

implementation

const
  { Єдине джерело стандартного набору. Порядок збігається з cmXxx (vy_events). }
  Std: array[0..cmCount - 1] of TStandardCommand = (
    (Id: 'close'; Spec: 'alt+f4'; Caption: 'Закрити вікно'; Action: cmClose;
     RibbonMenu: 'Файл'; Order: 100; SeparatorBefore: True),
    (Id: 'zoom'; Spec: 'super+up'; Caption: 'Розгорнути'; Action: cmZoom;
     RibbonMenu: 'Вікно'; Order: 10; SeparatorBefore: False),
    (Id: 'next-window'; Spec: 'alt+tab'; Caption: 'Наступне вікно'; Action: cmNextWindow;
     RibbonMenu: 'Вікно'; Order: 20; SeparatorBefore: False),
    (Id: 'menu'; Spec: 'f10'; Caption: 'Меню'; Action: cmMenu;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'dock'; Spec: 'super'; Caption: 'Док'; Action: cmDock;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'quit'; Spec: ''; Caption: 'Вийти'; Action: cmQuit;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'attention'; Spec: 'ctrl+alt+del'; Caption: 'Увага...'; Action: cmAttention;
     RibbonMenu: 'Вікно'; Order: 30; SeparatorBefore: True),
    (Id: 'task-manager'; Spec: 'ctrl+shift+esc'; Caption: 'Диспетчер завдань';
     Action: cmTaskMgr; RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'files'; Spec: 'super+e'; Caption: 'Командер'; Action: cmFiles;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'screen'; Spec: ''; Caption: 'Екран'; Action: cmScreen;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'settings'; Spec: ''; Caption: 'Налаштування'; Action: cmSettings;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'home-view'; Spec: ''; Caption: 'Стіл на місце'; Action: cmHomeView;
     RibbonMenu: 'Вікно'; Order: 40; SeparatorBefore: False),
    (Id: 'dashboard'; Spec: ''; Caption: 'Щиток'; Action: cmDashboard;
     RibbonMenu: ''; Order: 0; SeparatorBefore: False),
    (Id: 'action-search'; Spec: 'ctrl+shift+p'; Caption: 'Знайти дію...';
     Action: cmActionSearch; RibbonMenu: 'Вікно'; Order: 50; SeparatorBefore: False)
  );

const
  AppSpecCount = 16;
  AppSpecs: array[0..AppSpecCount - 1] of string = ('ctrl+n', 'ctrl+o', 'ctrl+s', 'ctrl+shift+s', 'ctrl+p',
    'ctrl+z', 'ctrl+y', 'ctrl+x', 'ctrl+c', 'ctrl+v', 'ctrl+a', 'ctrl+f', 'f3', 'ctrl+h', 'f9', 'ctrl+f9');

function AppSpecApproved(Key, Mods: LongInt): Boolean;
var
  I, K, M: LongInt;
begin
  for I := 0 to AppSpecCount - 1 do
    if ParseBinding(AppSpecs[I], K, M) and (K = Key) and (M = Mods) then
      Exit(True);
  AppSpecApproved := False;
end;

function StandardCount: LongInt;
begin
  StandardCount := cmCount;
end;

function StandardAt(Index: LongInt): TStandardCommand;
begin
  if (Index < 0) or (Index >= cmCount) then
  begin
    StandardAt := Default(TStandardCommand);
    StandardAt.Action := -1;
    Exit;
  end;
  StandardAt := Std[Index];
end;

function StandardIndex(const Id: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to cmCount - 1 do
    if Std[I].Id = Id then
      Exit(I);
  StandardIndex := -1;
end;

function StandardSpec(Index: LongInt): string;
begin
  if (Index < 0) or (Index >= cmCount) then
    Exit('');
  StandardSpec := Std[Index].Spec;
end;

function StandardId(Index: LongInt): string;
begin
  if (Index < 0) or (Index >= cmCount) then
    Exit('');
  StandardId := Std[Index].Id;
end;

function StandardCaption(Index: LongInt): string;
begin
  if (Index < 0) or (Index >= cmCount) then
    Exit('');
  StandardCaption := Std[Index].Caption;
end;

{ 'alt+f4' -> 'Alt+F4'. Регістр піднімаємо самі: стрічка показує підказку як є,
  і саме цей текст читає WmAppKeyCommand, коли зіставляє клавішу з пунктом меню. }
function StandardHintText(Index: LongInt): string;
var
  I: LongInt;
  Upper: Boolean;
begin
  StandardHintText := '';
  if (Index < 0) or (Index >= cmCount) then
    Exit;
  Upper := True;
  for I := 1 to Length(Std[Index].Spec) do
  begin
    if Upper then
      StandardHintText := StandardHintText + UpCase(Std[Index].Spec[I])
    else
      StandardHintText := StandardHintText + Std[Index].Spec[I];
    Upper := Std[Index].Spec[I] = '+';
  end;
end;

function StandardActionCode(Index: LongInt): LongInt;
begin
  if (Index < 0) or (Index >= cmCount) then
    Exit(-1);
  StandardActionCode := Std[Index].Action;
end;

function StandardRibbonCount(const Menu: string): LongInt;
var
  I: LongInt;
begin
  StandardRibbonCount := 0;
  for I := 0 to cmCount - 1 do
    if Std[I].RibbonMenu = Menu then
      Inc(StandardRibbonCount);
end;

{ K-й пункт меню стрічки. Порядок - за Order, за рівних - за місцем у таблиці,
  тож дві вставки в стрічку завжди дають той самий вигляд. }
function StandardRibbonItem(const Menu: string; K: LongInt): LongInt;
var
  I, J, N, Tmp: LongInt;
  Idx: array[0..cmCount - 1] of LongInt;
begin
  StandardRibbonItem := -1;
  N := 0;
  for I := 0 to cmCount - 1 do
    if Std[I].RibbonMenu = Menu then
    begin
      Idx[N] := I;
      Inc(N);
    end;
  for I := 1 to N - 1 do
    for J := I downto 1 do
      if Std[Idx[J]].Order < Std[Idx[J - 1]].Order then
      begin
        Tmp := Idx[J];
        Idx[J] := Idx[J - 1];
        Idx[J - 1] := Tmp;
      end
      else
        Break;
  if (K < 0) or (K >= N) then
    Exit(-1);
  StandardRibbonItem := Idx[K];
end;

procedure RegInit(var R: TCmdRegistry);
begin
  R.Count := 0;
end;

function RegFind(const R: TCmdRegistry; Key, Mods: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to R.Count - 1 do
    if (R.Cmd[I].Key = Key) and (R.Cmd[I].Mods = Mods) then
      Exit(I);
  RegFind := -1;
end;

function RegisterCommand(var R: TCmdRegistry; const Id, Spec: string): string;
var
  Key, Mods, StdIdx, I, SK, SM: LongInt;
begin
  if Id = '' then
    Exit('порожня назва команди');
  StdIdx := StandardIndex(Id);
  if (StdIdx >= 0) and (StandardSpec(StdIdx) = '') then
    Exit('команда ' + Id + ' не має клавіші (її виконують із меню або вікна "Увага")');
  if not ParseBinding(Spec, Key, Mods) then
    Exit('некоректна клавіша: ' + Spec);
  for I := 0 to R.Count - 1 do
    if R.Cmd[I].Id = Id then
      Exit('команда вже зареєстрована: ' + Id);
  if StdIdx >= 0 then
  begin
    ParseBinding(StandardSpec(StdIdx), SK, SM);
    if (Key <> SK) or (Mods <> SM) then
      Exit('нестандартна клавіша ' + BindingText(Key, Mods) + ' для стандартної команди ' +
           Id + ' (потрібна ' + StandardSpec(StdIdx) + ')');
  end
  else
    { клавіші стандартних команд зарезервовані }
    for I := 0 to cmCount - 1 do
    begin
      if StandardSpec(I) = '' then
        Continue;
      ParseBinding(StandardSpec(I), SK, SM);
      if (Key = SK) and (Mods = SM) then
        Exit('клавіша ' + StandardSpec(I) + ' зарезервована за стандартною командою ' +
             StandardId(I));
    end;
  I := RegFind(R, Key, Mods);
  if I >= 0 then
    Exit('клавіша ' + BindingText(Key, Mods) + ' уже зайнята командою ' + R.Cmd[I].Id);
  if R.Count >= CmdMax then
    Exit('реєстр команд заповнений');
  R.Cmd[R.Count].Id := Id;
  R.Cmd[R.Count].Key := Key;
  R.Cmd[R.Count].Mods := Mods;
  R.Cmd[R.Count].Action := StdIdx;   { -1 для нестандартних }
  Inc(R.Count);
  RegisterCommand := '';
end;

procedure RegisterStandard(var R: TCmdRegistry);
var
  I: LongInt;
begin
  for I := 0 to cmCount - 1 do
    if StandardSpec(I) <> '' then          { "вийти" не має клавіші }
      RegisterCommand(R, StandardId(I), StandardSpec(I));
end;

end.
