{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_icons: назви, межі індексів, стиль, дизеринг, доступ до
  арту. Модуль не змінюється — лише перевіряється. Без диска й мережі. }
program vy_icons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_icons;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Failures := 0;

  { 1. Назви за індексом: перший і останній. }
  Check(IconName(0) = 'Командер', 'назва першого значка');
  Check(IconName(IconCount - 1) = 'Вишня', 'назва останнього значка');

  { 2. Поза межами — порожній рядок, а не вигадана назва. }
  Check(IconName(-1) = '', 'індекс -1 → порожня назва');
  Check(IconName(IconCount) = '', 'індекс за межею → порожня назва');

  { 3. Стиль: 0 приймається, від'ємний і завеликий — ні. }
  Check(IconStyleApply(0), 'стиль 0 приймається');
  Check(not IconStyleApply(-1), 'стиль -1 відхиляється');
  Check(not IconStyleApply(99), 'стиль 99 відхиляється');
  Check(IconStyleApply(0), 'після відмов стиль 0 знову приймається');

  { 4. Дизеринг: поза межами — False, без падіння. }
  Check(not IconUsesVolumeDither(-1), 'дизеринг для -1 → False');
  Check(not IconUsesVolumeDither(IconCount), 'дизеринг за межею → False');

  { 5. Кожен наявний значок має чорнило. }
  Check(IconInkCount(0) > 0, 'перший значок має чорнило');
  Check(IconInkCount(IconCount - 1) > 0, 'останній значок має чорнило');

  { 6. ArtChar не падає на межах. }
  Check(ArtChar(0, 0, 0) <> #0, 'ArtChar повертає символ для кута');
  Check(ArtChar(-1, 0, 0) = ' ', 'ArtChar для -1 → пробіл');

  WriteLn('vy_icons selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
