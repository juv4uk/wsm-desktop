{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Ре╓стр команд з╕ стандартним набором (в╕ха M2, #948).

  Принцип "с╕мейства" (docs/UI-SYSTEM.md, розд╕л 2): стандартна д╕я ма╓ в ус╕х
  програм одну назву й одну клав╕шу. Тому ре╓стр ПЕРЕВ╤РЯ╢ при ре╓страц╕╖:
    * стандартна команда прийма╓ лише свою стандартну клав╕шу;
    * клав╕ша, зайнята ╕ншою командою або зарезервована за стандартною,
      в╕дхиля╓ться;
    * ту саму команду дв╕ч╕ заре╓струвати не можна.
  В╕дмова це текст помилки, а не пад╕ння.
}
unit vy_cmd;

{$mode objfpc}{$H+}

interface

uses
  vy_events;

const
  CmdMax = 32;

type
  TCommand = record
    Id: string;
    Key, Mods: LongInt;
    Action: LongInt;   { вбудована д╕я cmXxx або -1 для команди програми }
  end;

  TCmdRegistry = record
    Count: LongInt;
    Cmd: array[0..CmdMax - 1] of TCommand;
  end;

{ Стандартний наб╕р: 'close' alt+f4, 'zoom' super+up, 'next-window' alt+tab, 'menu' f10,
  'dock' super ("вишня"); 'quit' клав╕ш╕ не ма╓ (меню "Файл", в╕кно "Увага"). }
{ Затверджена таблиця сполучень програм (власник, 2026-12-14): програма не ма╓ власних,
  вона лише ставить у п╕дказку пункту меню одне з цих. }
function AppSpecApproved(Key, Mods: LongInt): Boolean;
function StandardIndex(const Id: string): LongInt;   { -1, якщо не стандартна }
function StandardSpec(Index: LongInt): string;
function StandardId(Index: LongInt): string;

procedure RegInit(var R: TCmdRegistry);
{ '' якщо прийнято, ╕накше причина в╕дмови. }
function RegisterCommand(var R: TCmdRegistry; const Id, Spec: string): string;
procedure RegisterStandard(var R: TCmdRegistry);
{ ╤ндекс команди за клав╕шею або -1. }
function RegFind(const R: TCmdRegistry; Key, Mods: LongInt): LongInt;

implementation

const
  StdIds: array[0..cmCount - 1] of string = ('close', 'zoom', 'next-window', 'menu', 'dock', 'quit', 'attention', 'task-manager', 'files', 'screen', 'settings', 'home-view', 'dashboard');
  StdSpecs: array[0..cmCount - 1] of string = ('alt+f4', 'super+up', 'alt+tab', 'f10', 'super', '', 'ctrl+alt+del', 'ctrl+shift+esc', 'super+e', '', '', '', '');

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
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9);
  Std := StandardIndex(Id);
  if (Std >= 0) and (StdSpecs[Std] = '') then
    Exit(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' ' + Id + ' '#$CE#$C5' '#$CD#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' ('#$A7#$A7' '#$D7#$C9#$CB#$CF#$CE#$D5#$C0#$D4#$D8' '#$A6#$DA' '#$CD#$C5#$CE#$C0' '#$C1#$C2#$CF' '#$D7#$A6#$CB#$CE#$C1' '#$22#$F5#$D7#$C1#$C7#$C1#$22')');
  if not ParseBinding(Spec, Key, Mods) then
    Exit(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1': ' + Spec);
  for I := 0 to R.Count - 1 do
    if R.Cmd[I].Id = Id then
      Exit(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D7#$D6#$C5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1': ' + Id);
  if Std >= 0 then
  begin
    ParseBinding(StdSpecs[Std], SK, SM);
    if (Key <> SK) or (Mods <> SM) then
      Exit(#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' ' + BindingText(Key, Mods) + ' '#$C4#$CC#$D1' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$CF#$A7' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' ' +
           Id + ' ('#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C1' ' + StdSpecs[Std] + ')');
  end
  else
    { клав╕ш╕ стандартних команд зарезервован╕ }
    for I := 0 to cmCount - 1 do
    begin
      if StdSpecs[I] = '' then
        Continue;
      ParseBinding(StdSpecs[I], SK, SM);
      if (Key = SK) and (Mods = SM) then
        Exit(#$CB#$CC#$C1#$D7#$A6#$DB#$C1' ' + StdSpecs[I] + ' '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$C1' '#$DA#$C1' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$CF#$C0' '#$CB#$CF#$CD#$C1#$CE#$C4#$CF#$C0' ' + StdIds[I]);
    end;
  I := RegFind(R, Key, Mods);
  if I >= 0 then
    Exit(#$CB#$CC#$C1#$D7#$A6#$DB#$C1' ' + BindingText(Key, Mods) + ' '#$D5#$D6#$C5' '#$DA#$C1#$CA#$CE#$D1#$D4#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$CF#$C0' ' + R.Cmd[I].Id);
  if R.Count >= CmdMax then
    Exit(#$D2#$C5#$A4#$D3#$D4#$D2' '#$CB#$CF#$CD#$C1#$CE#$C4' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C9#$CA);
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
    if StdSpecs[I] <> '' then          { "вийти" не ма╓ клав╕ш╕ }
      RegisterCommand(R, StdIds[I], StdSpecs[I]);
end;

end.
