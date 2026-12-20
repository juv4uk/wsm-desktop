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
}
unit vy_cmd;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_events;

const
  CmdMax = 32;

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

{ Стандартний набір: 'close' alt+f4, 'zoom' super+up, 'next-window' alt+tab, 'menu' f10,
  'dock' super ("вишня"); 'quit' клавіші не має (меню "Файл", вікно "Увага"). }
{ Затверджена таблиця сполучень програм (власник, 2026-12-14): програма не має власних,
  вона лише ставить у підказку пункту меню одне з цих. }
function AppSpecApproved(Key, Mods: LongInt): Boolean;
function StandardIndex(const Id: string): LongInt;   { -1, якщо не стандартна }
function StandardSpec(Index: LongInt): string;
function StandardId(Index: LongInt): string;

procedure RegInit(var R: TCmdRegistry);
{ '' якщо прийнято, інакше причина відмови. }
function RegisterCommand(var R: TCmdRegistry; const Id, Spec: string): string;
procedure RegisterStandard(var R: TCmdRegistry);
{ Індекс команди за клавішею або -1. }
function RegFind(const R: TCmdRegistry; Key, Mods: LongInt): LongInt;

implementation

const
  StdIds: array[0..cmCount - 1] of string = ('close', 'zoom', 'next-window', 'menu', 'dock', 'quit', 'attention', 'task-manager', 'files', 'screen', 'settings', 'home-view', 'dashboard', 'action-search');
  StdSpecs: array[0..cmCount - 1] of string = ('alt+f4', 'super+up', 'alt+tab', 'f10', 'super', '', 'ctrl+alt+del', 'ctrl+shift+esc', 'super+e', '', '', '', '', 'ctrl+shift+p');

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
  Result := False;
end;

function StandardIndex(const Id: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to cmCount - 1 do
    if StdIds[I] = Id then
      Exit(I);
  Result := -1;
end;

function StandardSpec(Index: LongInt): string;
begin
  Result := StdSpecs[Index];
end;

function StandardId(Index: LongInt): string;
begin
  Result := StdIds[Index];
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
  Result := -1;
end;

function RegisterCommand(var R: TCmdRegistry; const Id, Spec: string): string;
var
  Key, Mods, Std, I, SK, SM: LongInt;
begin
  if Id = '' then
    Exit('порожня назва команди');
  Std := StandardIndex(Id);
  if (Std >= 0) and (StdSpecs[Std] = '') then
    Exit('команда ' + Id + ' не має клавіші (її виконують із меню або вікна "Увага")');
  if not ParseBinding(Spec, Key, Mods) then
    Exit('некоректна клавіша: ' + Spec);
  for I := 0 to R.Count - 1 do
    if R.Cmd[I].Id = Id then
      Exit('команда вже зареєстрована: ' + Id);
  if Std >= 0 then
  begin
    ParseBinding(StdSpecs[Std], SK, SM);
    if (Key <> SK) or (Mods <> SM) then
      Exit('нестандартна клавіша ' + BindingText(Key, Mods) + ' для стандартної команди ' +
           Id + ' (потрібна ' + StdSpecs[Std] + ')');
  end
  else
    { клавіші стандартних команд зарезервовані }
    for I := 0 to cmCount - 1 do
    begin
      if StdSpecs[I] = '' then
        Continue;
      ParseBinding(StdSpecs[I], SK, SM);
      if (Key = SK) and (Mods = SM) then
        Exit('клавіша ' + StdSpecs[I] + ' зарезервована за стандартною командою ' + StdIds[I]);
    end;
  I := RegFind(R, Key, Mods);
  if I >= 0 then
    Exit('клавіша ' + BindingText(Key, Mods) + ' уже зайнята командою ' + R.Cmd[I].Id);
  if R.Count >= CmdMax then
    Exit('реєстр команд заповнений');
  R.Cmd[R.Count].Id := Id;
  R.Cmd[R.Count].Key := Key;
  R.Cmd[R.Count].Mods := Mods;
  R.Cmd[R.Count].Action := Std;   { -1 для нестандартних }
  Inc(R.Count);
  Result := '';
end;

procedure RegisterStandard(var R: TCmdRegistry);
var
  I: LongInt;
begin
  for I := 0 to cmCount - 1 do
    if StdSpecs[I] <> '' then          { "вийти" не має клавіші }
      RegisterCommand(R, StdIds[I], StdSpecs[I]);
end;

end.
