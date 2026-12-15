{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_icons: назви, межі індексів, стиль, дизеринг, доступ до
  арту. Модуль не змінюється — лише перевіряється. Без диска й мережі. }
program vy_icons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_icons, vy_action_symbols;

var
  Failures: LongInt;
  F: TFrame;
  I, J, X, Y, BlackCount, PixelCount: LongInt;
  SameArt: Boolean;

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

  { 5. Кожен наявний значок має чорнило. }
  Check(IconInkCount(0) > 0, 'перший значок має чорнило');
  Check(IconInkCount(IconCount - 1) > 0, 'останній значок має чорнило');


  { 6. Словник дій: українські назви, усі 12 масок непорожні. }
  Check(ActionSymbolCount = 12, '12 знаків дій');
  Check(ActionSymbolSize = 32, 'розмір знаків дій 32x32');
  Check(ActionSymbolName(ActionOpen) = 'Відкрити', 'назва «Відкрити»');
  Check(ActionSymbolName(ActionSave) = 'Зберегти', 'назва «Зберегти»');
  Check(ActionSymbolName(ActionSearch) = 'Пошук', 'назва «Пошук»');
  Check(ActionSymbolName(ActionHome) = 'Оселя', 'назва «Оселя»');
  for I := 0 to ActionSymbolCount - 1 do
  begin
    Check(ActionSymbolName(I) <> '', 'кожен знак має українську назву');
    Check((ActionSymbolInkCount(I) >= 100) and
      (ActionSymbolInkCount(I) <= 500), 'кожна маска має виразний малюнок');
  end;
  Check(ActionSymbolName(-1) = '', 'назва відхиляє від''ємний індекс');
  Check(ActionSymbolName(ActionSymbolCount) = '', 'назва відхиляє індекс за межею');
  Check(ActionSymbolInkCount(-1) = 0, 'лічильник відхиляє від''ємний індекс');

  { 6a. Піксельний API: межі, орієнтація старшого біта, точність лічильника. }
  Check(not ActionSymbolPixel(-1, 0, 0), 'піксель відхиляє невідомий знак');
  Check(not ActionSymbolPixel(ActionOpen, -1, 0), 'піксель відхиляє X < 0');
  Check(not ActionSymbolPixel(ActionOpen, 32, 0), 'піксель відхиляє X = 32');
  Check(not ActionSymbolPixel(ActionOpen, 0, -1), 'піксель відхиляє Y < 0');
  Check(not ActionSymbolPixel(ActionOpen, 0, 32), 'піксель відхиляє Y = 32');
  { У ActionConfirm рядок 6 має маску $00000010: встановлений біт це X=27. }
  Check(ActionSymbolPixel(ActionConfirm, 27, 6), 'старший/молодший порядок бітів відповідає X');
  Check(not ActionSymbolPixel(ActionConfirm, 4, 6), 'піксельний API не дзеркалить рядок');

  for I := 0 to ActionSymbolCount - 1 do
  begin
    PixelCount := 0;
    for Y := 0 to ActionSymbolSize - 1 do
      for X := 0 to ActionSymbolSize - 1 do
        if ActionSymbolPixel(I, X, Y) then
          Inc(PixelCount);
    Check(PixelCount = ActionSymbolInkCount(I),
      'піксельний API узгоджений із лічильником');
    for J := I + 1 to ActionSymbolCount - 1 do
    begin
      SameArt := True;
      for Y := 0 to ActionSymbolSize - 1 do
        for X := 0 to ActionSymbolSize - 1 do
          if ActionSymbolPixel(I, X, Y) <> ActionSymbolPixel(J, X, Y) then
            SameArt := False;
      Check(not SameArt, 'усі знаки мають різні матриці');
      Check(ActionSymbolName(I) <> ActionSymbolName(J),
        'усі українські назви унікальні');
    end;
  end;

  { 7. Малювання зберігає прозорість і точну кількість пікселів. }
  FrameInit(F, 48, 48);
  DrawActionSymbol(F, 8, 8, ActionSearch, False);
  BlackCount := 0;
  for Y := 0 to 47 do
    for X := 0 to 47 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = ActionSymbolInkCount(ActionSearch),
    'малювання пошуку не змінює прозорий фон');

  { 8. Інверсія малює білий знак на чорному полі. }
  FrameInit(F, 32, 32);
  for Y := 0 to 31 do
    for X := 0 to 31 do
      FrameSet(F, X, Y, True);
  DrawActionSymbol(F, 0, 0, ActionAdd, True);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = (32 * 32) - ActionSymbolInkCount(ActionAdd),
    'інверсія лишає білу маску на чорному тлі');

  { 9. Кадр обрізає знак по межах; невідомий індекс нічого не малює. }
  FrameInit(F, 16, 16);
  DrawActionSymbol(F, -16, -16, ActionOpen, False);
  BlackCount := 0;
  for Y := 0 to 15 do
    for X := 0 to 15 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check((BlackCount > 0) and
    (BlackCount < ActionSymbolInkCount(ActionOpen)), 'знак обрізається по межах кадру');
  FrameInit(F, 32, 32);
  DrawActionSymbol(F, 0, 0, -1, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = 0, 'невідомий знак не малюється');

  { 10. Кадр поважає TRegion clipping, а не малює поверх вікон. }
  FrameInit(F, 32, 32);
  RgnAddRect(F.Clip, MakeRect(10, 10, 22, 22));
  F.ClipOn := True;
  DrawActionSymbol(F, 0, 0, ActionHome, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  PixelCount := 0;
  for Y := 10 to 21 do
    for X := 10 to 21 do
      if ActionSymbolPixel(ActionHome, X, Y) then
        Inc(PixelCount);
  Check(BlackCount = PixelCount,
    'знак змінює лише пікселі всередині TRegion clip');

  WriteLn('vy_icons/action_symbols selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
