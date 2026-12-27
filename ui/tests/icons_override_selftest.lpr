{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє фактичне підключення двох незалежних user override-матриць у vy_icons,
  пріоритет значка теми та атомарну відмову на некоректній матриці.
  Перед запуском потрібні згенеровані override-матриці: ui/tools/icon_workbench.pas
  --apply-matrix ... --icon commander --style flat|mixed (крок «Icon sets
  self-tests» у ui-core.yml). Без них перевірка «плаский override має власну
  чорну матрицю» падає за задумом: у закоміченому vy_icons_overrides.inc
  плаского override для commander немає. }
program icons_override_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Check(IconStyleApply(0), 'плаский стиль доступний');
  { Закомічений ui/src/vy_icons_overrides.inc не має плаского override для
    commander: його щоразу створює крок «Icon sets self-tests» у
    .github/workflows/ui-core.yml перед цим самотестом. Без матриць перевірка
    падає за задумом, тож називаємо причину прямо, а не лише FAIL. }
  if IconInkCount(IconCommander) <> IconSize * IconSize then
  begin
    WriteLn(StdErr, 'FAIL: плаский override має власну чорну матрицю на 1024 пікселі');
    WriteLn(StdErr, '  Причина: матриці override не згенеровано. Закомічений');
    WriteLn(StdErr, '  ui/src/vy_icons_overrides.inc плаского override для commander не має.');
    WriteLn(StdErr, '  Їх готує верстат значків, як у кроці «Icon sets self-tests»:');
    WriteLn(StdErr, '    ui/tools/icon_workbench.pas --apply-matrix <чорна матриця> \');
    WriteLn(StdErr, '      --icon commander --style flat --override-dir <тека> --generate');
    WriteLn(StdErr, '  а після прогону --reset-override повертає вихідний inc.');
    Halt(1);
  end;
  WriteLn('PASS: плаский override має власну чорну матрицю на 1024 пікселі');

  Check(IconStyleApply(1), 'змішаний стиль доступний');
  Check(IconInkCount(IconCommander) = 0,
    'змішаний override незалежний: його біла матриця не підміняється пласкою');

  for I := 0 to IconSize - 1 do
    ThemeRows[I] := StringOfChar('#', IconSize);
  Check(IconThemeSet(IconCommander, ThemeRows),
    'повна матриця теми приймається');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'значок теми має пріоритет над змішаним override');

  ThemeRows[0] := '#';
  Check(not IconThemeSet(IconCommander, ThemeRows),
    'матриця теми з неправильною шириною відхиляється');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'невдала заміна теми не змінює попередню матрицю');

  IconThemeClear;
  Check(IconInkCount(IconCommander) = 0,
    'очищення теми повертає змішаний користувацький override');

  Check(IconStyleApply(0), 'повернення до плаского стилю');
  Check(IconInkCount(IconCommander) = IconSize * IconSize,
    'плаский override зберігся незалежно від змішаного й теми');

  WriteLn('vy_icons override selftest: OK');
end.
