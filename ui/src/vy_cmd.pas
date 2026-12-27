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

  Один функціональний опис (#1699). Стандартна команда створюється
  функцією StandardAt; стрічка, реєстр клавіш і модель дій читають той самий
  опис. Не дублюємо стандартний набір у масиві типізованих записів.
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

{ Єдиний стандартний опис формується функцією StandardAt. }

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
  StandardAt.Id := '';
  StandardAt.Spec := '';
  StandardAt.Caption := '';
  StandardAt.Action := -1;
  StandardAt.RibbonMenu := '';
  StandardAt.Order := 0;
  StandardAt.SeparatorBefore := False;
  case Index of
    cmClose:
      begin
        StandardAt.Id := 'close';
        StandardAt.Spec := 'alt+f4';
        StandardAt.Caption := 'Закрити вікно';
        StandardAt.Action := cmClose;
        StandardAt.RibbonMenu := StdRibbonFile;
        StandardAt.Order := 100;
        StandardAt.SeparatorBefore := True;
      end;
    cmZoom:
      begin
        StandardAt.Id := 'zoom';
        StandardAt.Spec := 'super+up';
        StandardAt.Caption := 'Розгорнути';
        StandardAt.Action := cmZoom;
        StandardAt.RibbonMenu := StdRibbonWindow;
        StandardAt.Order := 10;
      end;
    cmNextWindow:
      begin
        StandardAt.Id := 'next-window';
        StandardAt.Spec := 'alt+tab';
        StandardAt.Caption := 'Наступне вікно';
        StandardAt.Action := cmNextWindow;
        StandardAt.RibbonMenu := StdRibbonWindow;
        StandardAt.Order := 20;
      end;
    cmMenu:
      begin
        StandardAt.Id := 'menu';
        StandardAt.Spec := 'f10';
        StandardAt.Caption := 'Меню';
        StandardAt.Action := cmMenu;
      end;
    cmDock:
      begin
        StandardAt.Id := 'dock';
        StandardAt.Spec := 'super';
        StandardAt.Caption := 'Док';
        StandardAt.Action := cmDock;
      end;
    cmQuit:
      begin
        StandardAt.Id := 'quit';
        StandardAt.Caption := 'Вийти';
        StandardAt.Action := cmQuit;
      end;
    cmAttention:
      begin
        StandardAt.Id := 'attention';
        StandardAt.Spec := 'ctrl+alt+del';
        StandardAt.Caption := 'Увага...';
        StandardAt.Action := cmAttention;
        StandardAt.RibbonMenu := StdRibbonWindow;
        StandardAt.Order := 30;
        StandardAt.SeparatorBefore := True;
      end;
    cmTaskMgr:
      begin
        StandardAt.Id := 'task-manager';
        StandardAt.Spec := 'ctrl+shift+esc';
        StandardAt.Caption := 'Диспетчер завдань';
        StandardAt.Action := cmTaskMgr;
      end;
    cmFiles:
      begin
        StandardAt.Id := 'files';
        StandardAt.Spec := 'super+e';
        StandardAt.Caption := 'Командер';
        StandardAt.Action := cmFiles;
      end;
    cmScreen:
      begin
        StandardAt.Id := 'screen';
        StandardAt.Caption := 'Екран';
        StandardAt.Action := cmScreen;
      end;
    cmSettings:
      begin
        StandardAt.Id := 'settings';
        StandardAt.Caption := 'Налаштування';
        StandardAt.Action := cmSettings;
      end;
    cmHomeView:
      begin
        StandardAt.Id := 'home-view';
        StandardAt.Caption := 'Стіл на місце';
        StandardAt.Action := cmHomeView;
        StandardAt.RibbonMenu := StdRibbonWindow;
        StandardAt.Order := 40;
      end;
    cmDashboard:
      begin
        StandardAt.Id := 'dashboard';
        StandardAt.Caption := 'Щиток';
        StandardAt.Action := cmDashboard;
      end;
    cmActionSearch:
      begin
        StandardAt.Id := 'action-search';
        StandardAt.Spec := 'ctrl+shift+p';
        StandardAt.Caption := 'Знайти дію...';
        StandardAt.Action := cmActionSearch;
        StandardAt.RibbonMenu := StdRibbonWindow;
        StandardAt.Order := 50;
      end;
  end;
end;

function StandardIndex(const Id: string): LongInt;
var I: LongInt; Cmd: TStandardCommand;
begin
  for I := 0 to cmCount - 1 do
  begin
    Cmd := StandardAt(I);
    if Cmd.Id = Id then Exit(I);
  end;
  StandardIndex := -1;
end;

function StandardSpec(Index: LongInt): string;
var Cmd: TStandardCommand;
begin
  StandardSpec := '';
  if (Index < 0) or (Index >= cmCount) then Exit;
  Cmd := StandardAt(Index);
  StandardSpec := Cmd.Spec;
end;

function StandardId(Index: LongInt): string;
var Cmd: TStandardCommand;
begin
  StandardId := '';
  if (Index < 0) or (Index >= cmCount) then Exit;
  Cmd := StandardAt(Index);
  StandardId := Cmd.Id;
end;

function StandardCaption(Index: LongInt): string;
var Cmd: TStandardCommand;
begin
  StandardCaption := '';
  if (Index < 0) or (Index >= cmCount) then Exit;
  Cmd := StandardAt(Index);
  StandardCaption := Cmd.Caption;
end;

function StandardHintText(Index: LongInt): string;
var I: LongInt; Upper: Boolean; Cmd: TStandardCommand;
begin
  StandardHintText := '';
  if (Index < 0) or (Index >= cmCount) then Exit;
  Cmd := StandardAt(Index);
  Upper := True;
  for I := 1 to Length(Cmd.Spec) do
  begin
    if Upper and (Cmd.Spec[I] >= 'a') and (Cmd.Spec[I] <= 'z') then
      StandardHintText := StandardHintText + Chr(Ord(Cmd.Spec[I]) - Ord('a') + Ord('A'))
    else
      StandardHintText := StandardHintText + Cmd.Spec[I];
    Upper := Cmd.Spec[I] = '+';
  end;
end;

function StandardActionCode(Index: LongInt): LongInt;
var Cmd: TStandardCommand;
begin
  StandardActionCode := -1;
  if (Index < 0) or (Index >= cmCount) then Exit;
  Cmd := StandardAt(Index);
  StandardActionCode := Cmd.Action;
end;

function StandardRibbonCount(const Menu: string): LongInt;
var I: LongInt; Cmd: TStandardCommand;
begin
  StandardRibbonCount := 0;
  for I := 0 to cmCount - 1 do
  begin
    Cmd := StandardAt(I);
    if Cmd.RibbonMenu = Menu then Inc(StandardRibbonCount);
  end;
end;

function StandardRibbonItem(const Menu: string; K: LongInt): LongInt;
var
  I, J, N, Tmp: LongInt;
  Idx: array[0..cmCount - 1] of LongInt;
  Cmd, Previous: TStandardCommand;
begin
  StandardRibbonItem := -1;
  N := 0;
  for I := 0 to cmCount - 1 do
  begin
    Cmd := StandardAt(I);
    if Cmd.RibbonMenu = Menu then begin Idx[N] := I; Inc(N); end;
  end;
  for I := 1 to N - 1 do
    for J := I downto 1 do
    begin
      Cmd := StandardAt(Idx[J]);
      Previous := StandardAt(Idx[J - 1]);
      if Cmd.Order < Previous.Order then
      begin
        Tmp := Idx[J]; Idx[J] := Idx[J - 1]; Idx[J - 1] := Tmp;
      end
      else Break;
    end;
  if (K < 0) or (K >= N) then Exit(-1);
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
