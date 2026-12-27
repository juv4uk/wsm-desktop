{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Іконки програм на столі (ADR 0024): 32x32, один біт, з прозорими кутами. Малюнок власний,
  створений tools/pascal/wsm_gen_icons.pas (прості форми), у файлі vy_icons_data.inc.
  '#' чорний піксель, '.' білий, ' ' прозорий.
}
unit vy_icons;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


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
  IconCherry = 6;   { вишня - айдентика WSM }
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

function IconName(Icon: LongInt): ShortString;
{ Малює іконку з лівим верхнім кутом (X, Y); Inverse міняє чорне й біле (вибрана). }
procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Малює іконку з двох шарів - малюнок і маска силуету, як IconData у Lisa:
  піксель видно, лише якщо в масці '#'; '#' у малюнку чорний, '.' білий. }
procedure DrawMaskedIcon(var F: TFrame; X, Y: LongInt;
  const Art, Mask: array of string; Inverse: Boolean);
{ Скільки чорних пікселів у малюнку (для перевірки, що він не порожній). }
function IconInkCount(Icon: LongInt): LongInt;
{ Значок теми замість вбудованого (в обох стилях): IconSize рядків по IconSize знаків
  '#', '.', ' '. Інакше False, і нічого не змінено. }
function IconThemeSet(Icon: LongInt; const Rows: array of string): Boolean;
procedure IconThemeClear;

implementation

procedure DrawMaskedIcon(var F: TFrame; X, Y: LongInt;
  const Art, Mask: array of string; Inverse: Boolean);
var
  R, C: LongInt;
  Ch, Mk: Char;
begin
  for R := 0 to IconSize - 1 do
  begin
    if (R > High(Art)) or (R > High(Mask)) then
      Exit;
    for C := 1 to IconSize do
    begin
      if (C > Length(Art[R])) or (C > Length(Mask[R])) then
        Continue;
      Mk := Mask[R][C];
      if Mk <> '#' then
        Continue;
      Ch := Art[R][C];
      if Ch = ' ' then
        Continue;
      FrameSet(F, X + C - 1, Y + R, (Ch = '#') <> Inverse);
    end;
  end;
end;


var
  InitI, InitR: LongInt;
  IconUserFlatEnabled: array[0..IconCount - 1] of Boolean;
  IconUserMixedEnabled: array[0..IconCount - 1] of Boolean;
  IconUserFlatRows: array[0..IconCount - 1, 0..IconSize - 1] of string[IconSize];
  IconUserMixedRows: array[0..IconCount - 1, 0..IconSize - 1] of string[IconSize];
  { Плоский буфер теми; нульовий перший байт матриці означає "тема відсутня". }
  ThemeArt: array[0..IconCount * IconSize * IconSize - 1] of Char;

{$I vy_icons_data.inc}

function IconName(Icon: LongInt): ShortString;
begin
  IconName := '';
  if Icon = IconCommander then
    IconName := 'Командер'
  else if Icon = IconSettings then
    IconName := 'Налаштування'
  else if Icon = IconTasks then
    IconName := 'Диспетчер'
  else if Icon = IconSeed then
    IconName := 'Зерно'
  else if Icon = IconDashboard then
    IconName := 'Щиток'
  else if Icon = IconInstaller then
    IconName := 'Інсталятор'
  else if Icon = IconCherry then
    IconName := 'Вишня';
end;

function IconStyleApply(Style: LongInt): Boolean;
begin
  IconStyleApply := (Style >= 0) and (Style < IconStyleCount);
  if IconStyleApply then
    IconStyle := Style;
end;

function IconUsesVolumeDither(Icon: LongInt): Boolean;
begin
  { Дизеринг потрібен лише формам, яким він додає об'єм: шестерні, зерну й ягодам.
    Плоскі інтерфейсні значки лишаються піксель-в-піксель такими самими в обох стилях. }
  IconUsesVolumeDither := False;
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  IconUsesVolumeDither := IconDitherEnabled[Icon];
end;

function ArtChar(Icon, R, C: LongInt): Char;
begin
  { Порядок: значок теми, тоді власна матриця з верстата, тоді вбудований. }
  if ThemeArt[Icon * IconSize * IconSize] <> #0 then
    ArtChar := ThemeArt[Icon * IconSize * IconSize + R * IconSize + C]
  else if (IconStyle = 0) and IconUserFlatEnabled[Icon] then
    ArtChar := IconUserFlatRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUserMixedEnabled[Icon] then
    ArtChar := IconUserMixedRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUsesVolumeDither(Icon) then
    ArtChar := IconArtDither[Icon, R][C + 1]
  else
    ArtChar := IconArt[Icon, R][C + 1];
end;

function IconThemeSet(Icon: LongInt; const Rows: array of string): Boolean;
var
  R, C, Offset: LongInt;
begin
  IconThemeSet := False;
  if (Icon < 0) or (Icon >= IconCount) or (Length(Rows) <> IconSize) then
    Exit;
  for R := 0 to IconSize - 1 do
  begin
    if Length(Rows[R]) <> IconSize then
      Exit;
    for C := 1 to IconSize do
      if not (Rows[R][C] in ['#', '.', ' ']) then
        Exit;
  end;
  Offset := Icon * IconSize * IconSize;
  for R := 0 to IconSize - 1 do
    for C := 1 to IconSize do
      ThemeArt[Offset + R * IconSize + C - 1] := Rows[R][C];
  IconThemeSet := True;
end;

procedure IconThemeClear;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    ThemeArt[I * IconSize * IconSize] := #0;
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
  IconInkCount := 0;
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  for R := 0 to IconSize - 1 do
    for C := 0 to IconSize - 1 do
      if ArtChar(Icon, R, C) = '#' then
        Inc(IconInkCount);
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
