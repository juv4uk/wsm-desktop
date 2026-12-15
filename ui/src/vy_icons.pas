{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Іконки програм на столі (ADR 0024): 32x32, один біт, з прозорими кутами. Малюнок власний,
  створений ui/tools/gen_icons.py (прості форми), у файлі vy_icons_data.inc.
  '#' чорний піксель, '.' білий, ' ' прозорий.
}
unit vy_icons;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  vy_frame;

const
  IconCount = 7;
  IconSize = 32;
  IconCommander = 0;
  IconSettings = 1;
  IconTasks = 2;
  IconSeed = 3;
  IconCherry = 6;   { вишня — айдентика WSM }
  IconDashboard = 4;
  IconInstaller = 5;
  IconStyleCount = 2;   { 0 плоскі, 1 змішаний: дизеринг лише на об'ємних формах }

var
  { Збережене місце іконок на столі: -1 означає початкове (налаштування icon.N.x, icon.N.y). }
  IconSavedX, IconSavedY: array[0..IconCount - 1] of LongInt;
  { Стиль малюнка значків: 0 плоскі, 1 змішаний (дизеринг лише на об'ємних формах). }
  IconStyle: LongInt = 0;

{ Ставить стиль; повертає False (стиль не змінено), якщо поза 0..IconStyleCount - 1. }
function IconStyleApply(Style: LongInt): Boolean;

function IconName(Icon: LongInt): string;
{ Малює іконку з лівим верхнім кутом (X, Y); Inverse міняє чорне й біле (вибрана). }
procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Скільки чорних пікселів у малюнку (для перевірки, що він не порожній). }
function IconInkCount(Icon: LongInt): LongInt;

implementation

var
  InitI, InitR: LongInt;
  IconUserFlatEnabled: array[0..IconCount - 1] of Boolean;
  IconUserMixedEnabled: array[0..IconCount - 1] of Boolean;
  IconUserFlatRows: array[0..IconCount - 1, 0..IconSize - 1] of string[IconSize];
  IconUserMixedRows: array[0..IconCount - 1, 0..IconSize - 1] of string[IconSize];

{$I vy_icons_data.inc}

const
  Names: array[0..IconCount - 1] of string = ('Командер', 'Налаштування', 'Диспетчер', 'Зерно', 'Щиток', 'Інсталятор', 'Вишня');

function IconName(Icon: LongInt): string;
begin
  if (Icon < 0) or (Icon >= IconCount) then
    Exit('');
  Result := Names[Icon];
end;

function IconStyleApply(Style: LongInt): Boolean;
begin
  Result := (Style >= 0) and (Style < IconStyleCount);
  if Result then
    IconStyle := Style;
end;

function IconUsesVolumeDither(Icon: LongInt): Boolean;
begin
  { Дизеринг потрібен лише формам, яким він додає об'єм: шестерні, зерну й ягодам.
    Плоскі інтерфейсні значки лишаються піксель-в-піксель такими самими в обох стилях. }
  Result := False;
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  Result := IconDitherEnabled[Icon];
end;

function ArtChar(Icon, R, C: LongInt): Char;
begin
  if (IconStyle = 0) and IconUserFlatEnabled[Icon] then
    Result := IconUserFlatRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUserMixedEnabled[Icon] then
    Result := IconUserMixedRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUsesVolumeDither(Icon) then
    Result := IconArtDither[Icon, R][C + 1]
  else
    Result := IconArt[Icon, R][C + 1];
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
      Ch := ArtChar(Icon, R, C);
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
      if ArtChar(Icon, R, C) = '#' then
        Inc(Result);
end;

initialization
  for InitI := 0 to IconCount - 1 do
  begin
    IconSavedX[InitI] := -1;
    IconSavedY[InitI] := -1;
    IconUserFlatEnabled[InitI] := False;
    IconUserMixedEnabled[InitI] := False;
    for InitR := 0 to IconSize - 1 do
    begin
      IconUserFlatRows[InitI, InitR] := StringOfChar(' ', IconSize);
      IconUserMixedRows[InitI, InitR] := StringOfChar(' ', IconSize);
    end;
  end;
  {$I vy_icons_overrides.inc}
end.
