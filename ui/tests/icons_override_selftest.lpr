{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ фактичне п╕дключення двох незалежних user override-матриць у vy_icons,
  пр╕оритет значка теми та атомарну в╕дмову на некоректн╕й матриц╕. }
program icons_override_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_icons;

type
  TIconRows = array[0..IconSize - 1] of string;

var
  ThemeRows: TIconRows;
  I: LongInt;

procedure Check(const Condition: Boolean; const LabelText: string);
begin
  if not Condition then
  begin
    WriteLn(StdErr, 'FAIL: ', LabelText);
    Halt(1);
  end;
  WriteLn('PASS: ', LabelText);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Check(IconStyleApply(0), 'плаский стиль доступний');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'плаский override ма╓ власну чорну матрицю на 1024 п╕ксел╕');

  Check(IconStyleApply(1), 'зм╕шаний стиль доступний');
  Check(IconInkCount(IconCommander) = 0,
    'зм╕шаний override незалежний: його б╕ла матриця не п╕дм╕ня╓ться пласкою');

  for I := 0 to IconSize - 1 do
    ThemeRows[I] := StringOfChar('#', IconSize);
  Check(IconThemeSet(IconCommander, ThemeRows),
    'повна матриця теми прийма╓ться');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'значок теми ма╓ пр╕оритет над зм╕шаним override');

  ThemeRows[0] := '#';
  Check(not IconThemeSet(IconCommander, ThemeRows),
    'матриця теми з неправильною шириною в╕дхиля╓ться');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'невдала зам╕на теми не зм╕ню╓ попередню матрицю');

  IconThemeClear;
  Check(IconInkCount(IconCommander) = 0,
    'очищення теми поверта╓ зм╕шаний користувацький override');

  Check(IconStyleApply(0), 'повернення до плаского стилю');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'плаский override збер╕гся незалежно в╕д зм╕шаного й теми');

  WriteLn('vy_icons override selftest: OK');
end.
