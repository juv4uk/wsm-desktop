{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест системних піктограм 32x32: геометрія, прозорість, інверсія й межі. }
program vy_system_symbols_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_frame, vy_system_symbols;

const
  ExpectedNames: array[0..SystemSymbolCount - 1] of string = (
    'Система', 'Екран', 'Звук', 'Мережа', 'Живлення', 'Сховище',
    'Клавіатура', 'Мова', 'Безпека', 'Оновлення', 'Час', 'Користувачі',
    'Миша', 'Налаштування'
  );

var
  F, Scaled, Other: TFrame;
  Failures, I, J, X, Y, Ink, BlackCount, DX, DY: LongInt;
  ScaleExact, SameGlyph, OverlaySafe, ClipSafe, ExpectedPixel: Boolean;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function CountFramePixels(const AFrame: TFrame; AWidth, AHeight: LongInt): LongInt;
var
  PX, PY: LongInt;
begin
  Result := 0;
  for PY := 0 to AHeight - 1 do
    for PX := 0 to AWidth - 1 do
      if FrameGet(AFrame, PX, PY) then
        Inc(Result);
end;

begin
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Check(SystemSymbolSize = 32, 'розмір системних піктограм 32x32');
  Check(SystemSymbolCount = 14, 'кількість системних піктограм');
  Check(SystemSymbolName(SystemComputer) = 'Система', 'назва "Система"');
  Check(SystemSymbolName(SystemLanguage) = 'Мова', 'назва "Мова"');
  Check(SystemSymbolName(SystemUsers) = 'Користувачі', 'назва "Користувачі"');
  Check(SystemSymbolName(SystemSettings) = 'Налаштування', 'назва "Налаштування"');
  Check(SystemSymbolName(-1) = '', 'від''ємний індекс відхиляється');
  Check(SystemSymbolName(SystemSymbolCount) = '', 'індекс за межею відхиляється');
  Check(SystemSymbolInkCount(-1) = 0, 'лічильник відхиляє від''ємний індекс');
  Check(SystemSymbolInkCount(SystemSymbolCount) = 0,
    'лічильник відхиляє індекс за межею');

  for I := 0 to SystemSymbolCount - 1 do
    Check(SystemSymbolName(I) = ExpectedNames[I],
      'стале ім''я та індекс системного знака ' + IntToStr(I));

  { Кожна піктограма мусить малюватися в межах свого полотна. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Check(SystemSymbolName(I) <> '', 'кожна піктограма має українську назву');
    Ink := SystemSymbolInkCount(I);
    Check((Ink >= 24) and (Ink <= 500), 'піктограма має виразну кількість пікселів');
  end;

  { Каталог не повинен містити двох однакових растрових знаків або назв. }
  for I := 0 to SystemSymbolCount - 1 do
    for J := I + 1 to SystemSymbolCount - 1 do
    begin
      Check(SystemSymbolName(I) <> SystemSymbolName(J),
        'унікальні українські назви: ' + IntToStr(I) + ' / ' + IntToStr(J));
      FrameInit(F, SystemSymbolSize, SystemSymbolSize);
      FrameInit(Other, SystemSymbolSize, SystemSymbolSize);
      DrawSystemSymbol(F, 0, 0, I, False);
      DrawSystemSymbol(Other, 0, 0, J, False);
      SameGlyph := True;
      for Y := 0 to SystemSymbolSize - 1 do
        for X := 0 to SystemSymbolSize - 1 do
          if FrameGet(F, X, Y) <> FrameGet(Other, X, Y) then
            SameGlyph := False;
      Check(not SameGlyph,
        'унікальні силуети: ' + SystemSymbolName(I) + ' / ' +
        SystemSymbolName(J));
    end;

  { Прозорі пікселі всіх 14 знаків зберігають візерунок під ними. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        FrameSet(F, X, Y, ((X + Y) mod 3) = 0);
    FrameClone(F, Other);

    FrameInit(Scaled, SystemSymbolSize, SystemSymbolSize);
    DrawSystemSymbol(Scaled, 0, 0, I, False);
    DrawSystemSymbol(F, 0, 0, I, False);

    OverlaySafe := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
      begin
        ExpectedPixel := FrameGet(Other, X, Y) or FrameGet(Scaled, X, Y);
        if FrameGet(F, X, Y) <> ExpectedPixel then
          OverlaySafe := False;
      end;
    Check(OverlaySafe,
      'прозорий фон не змінює вміст під знаком: ' + SystemSymbolName(I));
  end;

  { Часткове перемальовування не повинно виходити за TFrame.Clip. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        FrameSet(F, X, Y, ((X + 2 * Y) mod 4) < 2);
    FrameClone(F, Other);

    FrameInit(Scaled, SystemSymbolSize, SystemSymbolSize);
    DrawSystemSymbol(Scaled, 0, 0, I, False);

    F.ClipOn := True;
    RgnAddRect(F.Clip, MakeRect(8, 8, 24, 24));
    DrawSystemSymbol(F, 0, 0, I, False);

    ClipSafe := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
      begin
        ExpectedPixel := FrameGet(Other, X, Y);
        if RgnContains(F.Clip, X, Y) and FrameGet(Scaled, X, Y) then
          ExpectedPixel := True;
        if FrameGet(F, X, Y) <> ExpectedPixel then
          ClipSafe := False;
      end;
    Check(ClipSafe,
      'малювання поважає область часткового кадру: ' + SystemSymbolName(I));
  end;

  { Прозорий кут не стирає вже намальований вміст. }
  FrameInit(F, 40, 40);
  FrameSet(F, 4, 4, True);
  DrawSystemSymbol(F, 4, 4, SystemComputer, False);
  Check(FrameGet(F, 4, 4), 'прозорий піксель не змінює попередній фон');

  { Кожна піктограма залишає прозорий однопіксельний периметр. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, 32, 32);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := 0;
    for X := 0 to 31 do
      if FrameGet(F, X, 0) or FrameGet(F, X, 31) then
        Inc(BlackCount);
    for Y := 1 to 30 do
      if FrameGet(F, 0, Y) or FrameGet(F, 31, Y) then
        Inc(BlackCount);
    Check(BlackCount = 0, 'прозорий периметр: ' + SystemSymbolName(I));
  end;
  { Масштаб 2x має точно повторювати кожен логічний піксель блоком 2x2. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, SystemSymbolSize, SystemSymbolSize);
    FrameInitScaled(Scaled, SystemSymbolSize, SystemSymbolSize, 2);
    DrawSystemSymbol(F, 0, 0, I, False);
    DrawSystemSymbol(Scaled, 0, 0, I, False);
    ScaleExact := True;
    for Y := 0 to SystemSymbolSize - 1 do
      for X := 0 to SystemSymbolSize - 1 do
        for DY := 0 to 1 do
          for DX := 0 to 1 do
            if FrameGet(F, X, Y) <>
               FrameGetPhys(Scaled, X * 2 + DX, Y * 2 + DY) then
              ScaleExact := False;
    Check(ScaleExact, 'масштаб 2x зберігає форму: ' + SystemSymbolName(I));
  end;

  { Інверсія кожного знака залишає чорним лише фон поза штрихами. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    FrameInit(F, 32, 32);
    for Y := 0 to 31 do
      for X := 0 to 31 do
        FrameSet(F, X, Y, True);
    DrawSystemSymbol(F, 0, 0, I, True);
    BlackCount := 0;
    for Y := 0 to 31 do
      for X := 0 to 31 do
        if FrameGet(F, X, Y) then
          Inc(BlackCount);
    Check(BlackCount = (32 * 32) - SystemSymbolInkCount(I),
      'інверсія без заливки прозорого фону: ' + SystemSymbolName(I));
  end;

  { Кожен знак коректно обрізається з усіх чотирьох боків кадру. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Ink := SystemSymbolInkCount(I);

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, -16, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обрізання зліва: ' + SystemSymbolName(I));

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обрізання справа: ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, -16, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обрізання згори: ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обрізання знизу: ' + SystemSymbolName(I));
  end;

  { Невідомий знак не повинен змінювати кадр. }
  FrameInit(F, 32, 32);
  DrawSystemSymbol(F, 0, 0, -1, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = 0, 'невідомий індекс нічого не малює');

  { Перевірки вставки знаків у вікно "Налаштування" повернуться разом із нею (PR #1344). }
  WriteLn('vy_system_symbols selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
