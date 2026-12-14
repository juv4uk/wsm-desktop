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
  IconCount = 4;
  IconSize = 32;
  IconCommander = 0;
  IconSettings = 1;
  IconTasks = 2;
  IconSeed = 3;

function IconName(Icon: LongInt): string;
{ Малює іконку з лівим верхнім кутом (X, Y); Inverse міняє чорне й біле (вибрана). }
procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Скільки чорних пікселів у малюнку (для перевірки, що він не порожній). }
function IconInkCount(Icon: LongInt): LongInt;

implementation

{$I vy_icons_data.inc}

const
  Names: array[0..IconCount - 1] of string = ('Командер', 'Налаштування', 'Диспетчер', 'Зерно');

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

end.
