{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ╤конки програм на стол╕ (ADR 0024): 32x32, один б╕т, з прозорими кутами. Малюнок власний,
  створений tools/pascal/wsm_gen_icons.pas (прост╕ форми), у файл╕ vy_icons_data.inc.
  '#' чорний п╕ксель, '.' б╕лий, ' ' прозорий.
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
  IconCherry = 6;   { вишня - айдентика WSM }
  IconDashboard = 4;
  IconInstaller = 5;
  IconStyleCount = 2;   { 0 плоск╕, 1 зм╕шаний: дизеринг лише на об'╓мних формах }

var
  { Збережене м╕сце ╕конок на стол╕: -1 означа╓ початкове (налаштування icon.N.x, icon.N.y). }
  IconSavedX, IconSavedY: array[0..IconCount - 1] of LongInt;
  { Стиль малюнка значк╕в: 0 плоск╕, 1 зм╕шаний (дизеринг лише на об'╓мних формах). }
  IconStyle: LongInt = 0;

{ Ставить стиль; поверта╓ False (стиль не зм╕нено), якщо поза 0..IconStyleCount - 1. }
function IconStyleApply(Style: LongInt): Boolean;

function IconName(Icon: LongInt): string;
{ Малю╓ ╕конку з л╕вим верхн╕м кутом (X, Y); Inverse м╕ня╓ чорне й б╕ле (вибрана). }
procedure DrawIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Малю╓ ╕конку з двох шар╕в - малюнок ╕ маска силуету, як IconData у Lisa:
  п╕ксель видно, лише якщо в масц╕ '#'; '#' у малюнку чорний, '.' б╕лий. }
procedure DrawMaskedIcon(var F: TFrame; X, Y: LongInt;
  const Art, Mask: array of string; Inverse: Boolean);
{ Ск╕льки чорних п╕ксел╕в у малюнку (для перев╕рки, що в╕н не порожн╕й). }
function IconInkCount(Icon: LongInt): LongInt;
{ Значок теми зам╕сть вбудованого (в обох стилях): IconSize рядк╕в по IconSize знак╕в
  '#', '.', ' '. ╤накше False, ╕ н╕чого не зм╕нено. }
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
  { Значки теми: порожн╕й рядок 0 означа╓ "вбудований". }
  ThemeArt: array[0..IconCount - 1, 0..IconSize - 1] of string;

{$I vy_icons_data.inc}

const
  Names: array[0..IconCount - 1] of string = (#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'', #$FA#$C5#$D2#$CE#$CF'', #$FD#$C9#$D4#$CF#$CB'', #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'', #$F7#$C9#$DB#$CE#$D1'');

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
  { Дизеринг потр╕бен лише формам, яким в╕н дода╓ об'╓м: шестерн╕, зерну й ягодам.
    Плоск╕ ╕нтерфейсн╕ значки лишаються п╕ксель-в-п╕ксель такими самими в обох стилях. }
  Result := False;
  if (Icon < 0) or (Icon >= IconCount) then
    Exit;
  Result := IconDitherEnabled[Icon];
end;

function ArtChar(Icon, R, C: LongInt): Char;
begin
  { Порядок: значок теми, тод╕ власна матриця з верстата, тод╕ вбудований. }
  if ThemeArt[Icon, R] <> '' then
    Result := ThemeArt[Icon, R][C + 1]
  else if (IconStyle = 0) and IconUserFlatEnabled[Icon] then
    Result := IconUserFlatRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUserMixedEnabled[Icon] then
    Result := IconUserMixedRows[Icon, R][C + 1]
  else if (IconStyle = 1) and IconUsesVolumeDither(Icon) then
    Result := IconArtDither[Icon, R][C + 1]
  else
    Result := IconArt[Icon, R][C + 1];
end;

function IconThemeSet(Icon: LongInt; const Rows: array of string): Boolean;
var
  R, C: LongInt;
begin
  Result := False;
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
  for R := 0 to IconSize - 1 do
    ThemeArt[Icon, R] := Rows[R];
  Result := True;
end;

procedure IconThemeClear;
var
  I, R: LongInt;
begin
  for I := 0 to IconCount - 1 do
    for R := 0 to IconSize - 1 do
      ThemeArt[I, R] := '';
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
