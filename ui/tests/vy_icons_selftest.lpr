{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_icons: каталог, межі індексів і двостильовий контракт.
  Перевіряє кожну іконку 32×32 через публічний API малювання.
  Без диска й мережі. }

program vy_icons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_icons;

const
  ExpectedNames: array[0..6] of string = (
    'Командер',
    'Налаштування',
    'Диспетчер',
    'Зерно',
    'Щиток',
    'Інсталятор',
    'Вишня'
  );

  { Об'ємний дизеринг допускається лише для шестерні, зерна та ягід.
    Решта чотири піктограми мають бути побітово однаковими в обох стилях. }
  ExpectedDither: array[0..6] of Boolean = (
    False, True, False, True, False, False, True
  );

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function FrameBlackCount(const F: TFrame): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

procedure TestCatalog;
var
  I: LongInt;
begin
  Check(IconCount = Length(ExpectedNames), 'кількість іконок відповідає каталогу');

  for I := 0 to IconCount - 1 do
  begin
    Check(IconName(I) = ExpectedNames[I],
      'назва іконки ' + IntToStr(I) + ' відповідає каталогу');
    Check(IconInkCount(I) > 0,
      'іконка ' + ExpectedNames[I] + ' має чорні пікселі');
  end;

  Check(IconName(-1) = '', 'індекс -1 → порожня назва');
  Check(IconName(IconCount) = '', 'індекс за межею → порожня назва');
end;

procedure TestStyleSelection;
begin
  Check(IconStyleApply(0), 'стиль 0 приймається');
  Check(not IconStyleApply(-1), 'від''ємний стиль відхиляється');
  Check(not IconStyleApply(IconStyleCount), 'стиль за межею відхиляється');

  { Невдалий вибір не повинен змінити чинний стиль. }
  Check(IconStyleApply(0), 'після відмови стиль 0 лишається доступним');
  Check(IconStyleApply(1), 'стиль 1 приймається');
  Check(not IconStyleApply(99), 'довільний невідомий стиль відхиляється');
  Check(IconStyleApply(0), 'після перевірок стиль повертається до 0');
end;

procedure TestDitherContract;
var
  Plain, Mixed: TFrame;
  I, X, Y, PlainCount, MixedCount, Different: LongInt;
  Expected: Boolean;
begin
  for I := 0 to IconCount - 1 do
  begin
    Expected := ExpectedDither[I];

    FrameInit(Plain, IconSize, IconSize);
    Check(IconStyleApply(0), 'вибір плаского стилю для ' + ExpectedNames[I]);
    DrawIcon(Plain, 0, 0, I, False);
    PlainCount := FrameBlackCount(Plain);
    Check(PlainCount > 0, 'плаский рендер не порожній: ' + ExpectedNames[I]);
    Check(PlainCount = IconInkCount(I),
      'IconInkCount узгоджений із пласким кадром: ' + ExpectedNames[I]);

    FrameInit(Mixed, IconSize, IconSize);
    Check(IconStyleApply(1), 'вибір змішаного стилю для ' + ExpectedNames[I]);
    DrawIcon(Mixed, 0, 0, I, False);
    MixedCount := FrameBlackCount(Mixed);
    Check(MixedCount > 0, 'змішаний рендер не порожній: ' + ExpectedNames[I]);
    Check(MixedCount = IconInkCount(I),
      'IconInkCount узгоджений зі змішаним кадром: ' + ExpectedNames[I]);

    Different := 0;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
        if FrameGet(Plain, X, Y) <> FrameGet(Mixed, X, Y) then
          Inc(Different);

    if Expected then
      Check(Different > 0,
        'дизеринг змінює лише об''ємну форму: ' + ExpectedNames[I])
    else
      Check(Different = 0,
        'пласка піктограма незмінна між стилями: ' + ExpectedNames[I]);
  end;

  Check(IconStyleApply(0), 'після порівняння лишається плаский стиль');
end;

procedure TestInvalidDrawIsNoop;
var
  F: TFrame;
  X, Y: LongInt;
  Unchanged: Boolean;
begin
  FrameInit(F, IconSize, IconSize);

  { Початковий кадр повністю чорний, тому будь-який запис стане помітним. }
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      FrameSet(F, X, Y, True);

  DrawIcon(F, 0, 0, -1, False);
  DrawIcon(F, 0, 0, IconCount, False);

  Unchanged := True;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if not FrameGet(F, X, Y) then
        Unchanged := False;

  Check(Unchanged, 'невідомі індекси DrawIcon не змінюють кадр');
end;

begin
  TestCatalog;
  TestStyleSelection;
  TestDitherContract;
  TestInvalidDrawIsNoop;

  WriteLn('vy_icons selftest: ', Checks, ' перевірок, ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
