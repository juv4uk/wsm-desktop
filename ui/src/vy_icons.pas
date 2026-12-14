{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Іконки програм на столі (ADR 0024): 32x32, один біт, з прозорими кутами. Малюнок власний,
  створений ui/tools/gen_icons.py (прості форми), у файлі vy_icons_data.inc.
  '#' чорний піксель, '.' білий, ' ' прозорий.
}
unit vy_icons;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
<<<<<<< HEAD
  IconCount = 7;
=======
  IconCount = 6;
>>>>>>> origin/feat/cherry-icon
  IconSize = 32;
  IconCommander = 0;
  IconSettings = 1;
  IconTasks = 2;
  IconSeed = 3;
  IconCherry = 5;   { вишня — айдентика WSM }
  IconDashboard = 4;
  IconInstaller = 5;
  IconCherry = 6;   { вишня — айдентика WSM }

var
  { Збережене місце іконок на столі: -1 означає початкове (налаштування icon.N.x, icon.N.y). }
  IconSavedX, IconSavedY: array[0..IconCount - 1] of LongInt;

function IconName(Icon: LongInt): string;
{ Малює іконку з лівим верхнім кутом (X, Y); Inverse міняє чорне й біле (вибрана). }
procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Скільки чорних пікселів у малюнку (для перевірки, що він не порожній). }
function IconInkCount(Icon: LongInt): LongInt;

implementation

var
  InitI: LongInt;

{$I vy_icons_data.inc}

const
<<<<<<< HEAD
  Names: array[0..IconCount - 1] of string = ('Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Інсталятор', 'Вишня');
=======
  Names: array[0..IconCount - 1] of string = ('Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Вишня');
>>>>>>> origin/feat/cherry-icon

function IconName(Icon: LongInt): string;
begin
  if (Icon < 0) or (Icon >= IconCount) then
    Exit('');
  Result := Names[Icon];
end;

procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
var
  R, C: LongInt;
  Ch: Char;
begin
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  for R := 0 to IconSize - 1 do
    for C := 0 to IconSize - 1 do
    begin
      Ch := IconArt[Icon, R][C + 1];
      if Ch = ' ' then
        Continue;
      FrameSet(F, X + C, Y + R, (Ch = '#') <> Inverse);
    end;
end;

function IconInkCount(Icon: LongInt): LongInt;
var
  R, C: LongInt;
begin
  Result := 0;
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  for R := 0 to IconSize - 1 do
    for C := 0 to IconSize - 1 do
      if IconArt[Icon, R][C + 1] = '#' then
        Inc(Result);
end;

initialization
  for InitI := 0 to IconCount - 1 do
  begin
    IconSavedX[InitI] := -1;
    IconSavedY[InitI] := -1;
  end;
end.
