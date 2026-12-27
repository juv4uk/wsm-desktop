{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_icons: каталог, межі індексів і двостильовий контракт.
  Перевіряє кожну іконку 32x32 через публічний API малювання.
  Без диска й мережі. }

program vy_icons_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_frame, vy_icons;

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
  FrameBlackCount := 0;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if FrameGet(F, X, Y) then
        Inc(FrameBlackCount);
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

  Check(IconName(-1) = '', 'індекс -1 -> порожня назва');
  Check(IconName(IconCount) = '', 'індекс за межею -> порожня назва');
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

procedure FillChecker(var F: TFrame);
var
  X, Y: LongInt;
begin
  FrameInit(F, IconSize, IconSize);
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      FrameSet(F, X, Y, ((X + Y) and 1) = 0);
end;

procedure TestInverseAndTransparency;
var
  Base, Normal, Inverse: TFrame;
  I, Style, X, Y, SameCount, DifferentCount: LongInt;
  A, B, Original: Boolean;
begin
  for Style := 0 to IconStyleCount - 1 do
    for I := 0 to IconCount - 1 do
    begin
      FillChecker(Base);
      FrameClone(Base, Normal);
      FrameClone(Base, Inverse);

      Check(IconStyleApply(Style), 'стиль для інверсії ' + ExpectedNames[I]);
      DrawIcon(Normal, 0, 0, I, False);
      DrawIcon(Inverse, 0, 0, I, True);

      SameCount := 0;
      DifferentCount := 0;
      for Y := 0 to IconSize - 1 do
        for X := 0 to IconSize - 1 do
        begin
          Original := FrameGet(Base, X, Y);
          A := FrameGet(Normal, X, Y);
          B := FrameGet(Inverse, X, Y);

          if A = B then
          begin
            Inc(SameCount);
            Check(A = Original,
              'прозорий піксель зберігає фон: ' + ExpectedNames[I]);
          end
          else
          begin
            Inc(DifferentCount);
            Check(A <> B,
              'намальований піксель точно інвертується: ' + ExpectedNames[I]);
          end;
        end;

      Check(SameCount > 0,
        'іконка має прозорі пікселі: ' + ExpectedNames[I]);
      Check(DifferentCount > 0,
        'іконка має видимі пікселі: ' + ExpectedNames[I]);
    end;

  Check(IconStyleApply(0), 'інверсійний тест повертає плаский стиль');
end;

procedure TestClipping;
var
  Base, Full, Clipped: TFrame;
  I, X, Y, InsideCount, OutsideCount: LongInt;
  Expected, Actual, Original: Boolean;
begin
  for I := 0 to IconCount - 1 do
  begin
    FillChecker(Base);
    FrameClone(Base, Full);
    FrameClone(Base, Clipped);

    RgnClear(Clipped.Clip);
    RgnAddRect(Clipped.Clip, MakeRect(8, 8, 24, 24));
    Clipped.ClipOn := True;

    Check(IconStyleApply(0), 'стиль для clipping ' + ExpectedNames[I]);
    DrawIcon(Full, 0, 0, I, False);
    DrawIcon(Clipped, 0, 0, I, False);

    InsideCount := 0;
    OutsideCount := 0;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
      begin
        Expected := FrameGet(Full, X, Y);
        Actual := FrameGet(Clipped, X, Y);
        Original := FrameGet(Base, X, Y);

        if RgnContains(Clipped.Clip, X, Y) then
        begin
          Inc(InsideCount);
          Check(Actual = Expected,
            'всередині clip відтворюється повний рендер: ' + ExpectedNames[I]);
        end
        else
        begin
          Inc(OutsideCount);
          Check(Actual = Original,
            'за межами clip фон не змінюється: ' + ExpectedNames[I]);
        end;
      end;

    Check(InsideCount = 16 * 16,
      'clip має очікувану площу 256 пікселів: ' + ExpectedNames[I]);
    Check(OutsideCount = IconSize * IconSize - 16 * 16,
      'зовнішня область clip не порожня: ' + ExpectedNames[I]);
  end;
end;


procedure TestThemeOverrideAndClear;
type
  TThemeRows = array[0..IconSize - 1] of string;
  TShortThemeRows = array[0..IconSize - 2] of string;
var
  Rows: TThemeRows;
  ShortRows: TShortThemeRows;
  F: TFrame;
  R: LongInt;
begin
  Check(IconStyleApply(0), 'перед темою вибрано плаский стиль');
  for R := 0 to IconSize - 1 do
    Rows[R] := StringOfChar(' ', IconSize);
  Rows[0][1] := '#';
  Check(IconThemeSet(IconCommander, Rows), 'тема приймає рівно 32 рядки по 32 знаки');

  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  Check(FrameBlackCount(F) = 1, 'тема замінює вбудовану іконку одним пікселем');

  for R := 0 to IconSize - 2 do
    ShortRows[R] := StringOfChar(' ', IconSize);
  Check(not IconThemeSet(IconCommander, ShortRows),
    'тема з 31 рядком відхиляється');

  Rows[1][2] := 'x';
  Check(not IconThemeSet(IconCommander, Rows),
    'тема з недозволеним символом відхиляється');
  Rows[1][2] := ' ';

  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  Check(FrameBlackCount(F) = 1,
    'невдала заміна не пошкоджує попередню тему');

  for R := 0 to IconSize - 1 do
    Rows[R] := StringOfChar('.', IconSize);
  Check(IconThemeSet(IconSettings, Rows), 'друга тема приймається окремо');
  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconSettings, False);
  Check(FrameBlackCount(F) = 0, 'друга тема повністю замінює малюнок');

  IconThemeClear;
  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  Check(FrameBlackCount(F) = IconInkCount(IconCommander),
    'очищення повертає вбудовану іконку Командера');
  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconSettings, False);
  Check(FrameBlackCount(F) = IconInkCount(IconSettings),
    'очищення повертає вбудовану іконку Налаштувань');
end;


begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  TestCatalog;
  TestStyleSelection;
  TestDitherContract;
  TestInvalidDrawIsNoop;
  TestInverseAndTransparency;
  TestClipping;
  TestThemeOverrideAndClear;

  WriteLn('vy_icons selftest: ', Checks, ' перевірок, ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
