{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_icons: каталог, меж╕ ╕ндекс╕в ╕ двостильовий контракт.
  Перев╕ря╓ кожну ╕конку 32x32 через публ╕чний API малювання.
  Без диска й мереж╕. }

program vy_icons_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_frame, vy_icons;

const
  ExpectedNames: array[0..6] of string = (
    'Командер',
    'Налаштування',
    'Диспетчер',
    'Зерно',
    'Щиток',
    '╤нсталятор',
    'Вишня'
  );

  { Об'╓мний дизеринг допуска╓ться лише для шестерн╕, зерна та яг╕д.
    Решта чотири п╕ктограми мають бути поб╕тово однаковими в обох стилях. }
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
  Check(IconCount = Length(ExpectedNames), 'к╕льк╕сть ╕конок в╕дпов╕да╓ каталогу');

  for I := 0 to IconCount - 1 do
  begin
    Check(IconName(I) = ExpectedNames[I],
      'назва ╕конки ' + IntToStr(I) + ' в╕дпов╕да╓ каталогу');
    Check(IconInkCount(I) > 0,
      '╕конка ' + ExpectedNames[I] + ' ма╓ чорн╕ п╕ксел╕');
  end;

  Check(IconName(-1) = '', '╕ндекс -1 -> порожня назва');
  Check(IconName(IconCount) = '', '╕ндекс за межею -> порожня назва');
end;

procedure TestStyleSelection;
begin
  Check(IconStyleApply(0), 'стиль 0 прийма╓ться');
  Check(not IconStyleApply(-1), 'в╕д''╓мний стиль в╕дхиля╓ться');
  Check(not IconStyleApply(IconStyleCount), 'стиль за межею в╕дхиля╓ться');

  { Невдалий виб╕р не повинен зм╕нити чинний стиль. }
  Check(IconStyleApply(0), 'п╕сля в╕дмови стиль 0 лиша╓ться доступним');
  Check(IconStyleApply(1), 'стиль 1 прийма╓ться');
  Check(not IconStyleApply(99), 'дов╕льний нев╕домий стиль в╕дхиля╓ться');
  Check(IconStyleApply(0), 'п╕сля перев╕рок стиль поверта╓ться до 0');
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
    Check(IconStyleApply(0), 'виб╕р плаского стилю для ' + ExpectedNames[I]);
    DrawIcon(Plain, 0, 0, I, False);
    PlainCount := FrameBlackCount(Plain);
    Check(PlainCount > 0, 'плаский рендер не порожн╕й: ' + ExpectedNames[I]);
    Check(PlainCount = IconInkCount(I),
      'IconInkCount узгоджений ╕з пласким кадром: ' + ExpectedNames[I]);

    FrameInit(Mixed, IconSize, IconSize);
    Check(IconStyleApply(1), 'виб╕р зм╕шаного стилю для ' + ExpectedNames[I]);
    DrawIcon(Mixed, 0, 0, I, False);
    MixedCount := FrameBlackCount(Mixed);
    Check(MixedCount > 0, 'зм╕шаний рендер не порожн╕й: ' + ExpectedNames[I]);
    Check(MixedCount = IconInkCount(I),
      'IconInkCount узгоджений з╕ зм╕шаним кадром: ' + ExpectedNames[I]);

    Different := 0;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
        if FrameGet(Plain, X, Y) <> FrameGet(Mixed, X, Y) then
          Inc(Different);

    if Expected then
      Check(Different > 0,
        'дизеринг зм╕ню╓ лише об''╓мну форму: ' + ExpectedNames[I])
    else
      Check(Different = 0,
        'пласка п╕ктограма незм╕нна м╕ж стилями: ' + ExpectedNames[I]);
  end;

  Check(IconStyleApply(0), 'п╕сля пор╕вняння лиша╓ться плаский стиль');
end;

procedure TestInvalidDrawIsNoop;
var
  F: TFrame;
  X, Y: LongInt;
  Unchanged: Boolean;
begin
  FrameInit(F, IconSize, IconSize);

  { Початковий кадр повн╕стю чорний, тому будь-який запис стане пом╕тним. }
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

  Check(Unchanged, 'нев╕дом╕ ╕ндекси DrawIcon не зм╕нюють кадр');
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

      Check(IconStyleApply(Style), 'стиль для ╕нверс╕╖ ' + ExpectedNames[I]);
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
              'прозорий п╕ксель збер╕га╓ фон: ' + ExpectedNames[I]);
          end
          else
          begin
            Inc(DifferentCount);
            Check(A <> B,
              'намальований п╕ксель точно ╕нверту╓ться: ' + ExpectedNames[I]);
          end;
        end;

      Check(SameCount > 0,
        '╕конка ма╓ прозор╕ п╕ксел╕: ' + ExpectedNames[I]);
      Check(DifferentCount > 0,
        '╕конка ма╓ видим╕ п╕ксел╕: ' + ExpectedNames[I]);
    end;

  Check(IconStyleApply(0), '╕нверс╕йний тест поверта╓ плаский стиль');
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
            'всередин╕ clip в╕дтворю╓ться повний рендер: ' + ExpectedNames[I]);
        end
        else
        begin
          Inc(OutsideCount);
          Check(Actual = Original,
            'за межами clip фон не зм╕ню╓ться: ' + ExpectedNames[I]);
        end;
      end;

    Check(InsideCount = 16 * 16,
      'clip ма╓ оч╕кувану площу 256 п╕ксел╕в: ' + ExpectedNames[I]);
    Check(OutsideCount = IconSize * IconSize - 16 * 16,
      'зовн╕шня область clip не порожня: ' + ExpectedNames[I]);
  end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  TestCatalog;
  TestStyleSelection;
  TestDitherContract;
  TestInvalidDrawIsNoop;
  TestInverseAndTransparency;
  TestClipping;

  WriteLn('vy_icons selftest: ', Checks, ' перев╕рок, ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
