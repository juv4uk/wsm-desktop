{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест системних п╕ктограм 32x32: геометр╕я, прозор╕сть, ╕нверс╕я й меж╕. }
program vy_system_symbols_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_frame, vy_system_symbols;

const
  ExpectedNames: array[0..SystemSymbolCount - 1] of string = (
    'Система', 'Екран', 'Звук', 'Мережа', 'Живлення', 'Сховище',
    'Клав╕атура', 'Мова', 'Безпека', 'Оновлення', 'Час', 'Користувач╕',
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Check(SystemSymbolSize = 32, 'розм╕р системних п╕ктограм 32x32');
  Check(SystemSymbolCount = 14, 'к╕льк╕сть системних п╕ктограм');
  Check(SystemSymbolName(SystemComputer) = 'Система', 'назва "Система"');
  Check(SystemSymbolName(SystemLanguage) = 'Мова', 'назва "Мова"');
  Check(SystemSymbolName(SystemUsers) = 'Користувач╕', 'назва "Користувач╕"');
  Check(SystemSymbolName(SystemSettings) = 'Налаштування', 'назва "Налаштування"');
  Check(SystemSymbolName(-1) = '', 'в╕д''╓мний ╕ндекс в╕дхиля╓ться');
  Check(SystemSymbolName(SystemSymbolCount) = '', '╕ндекс за межею в╕дхиля╓ться');
  Check(SystemSymbolInkCount(-1) = 0, 'л╕чильник в╕дхиля╓ в╕д''╓мний ╕ндекс');
  Check(SystemSymbolInkCount(SystemSymbolCount) = 0,
    'л╕чильник в╕дхиля╓ ╕ндекс за межею');

  for I := 0 to SystemSymbolCount - 1 do
    Check(SystemSymbolName(I) = ExpectedNames[I],
      'стале ╕м''я та ╕ндекс системного знака ' + IntToStr(I));

  { Кожна п╕ктограма мусить малюватися в межах свого полотна. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Check(SystemSymbolName(I) <> '', 'кожна п╕ктограма ма╓ укра╖нську назву');
    Ink := SystemSymbolInkCount(I);
    Check((Ink >= 24) and (Ink <= 500), 'п╕ктограма ма╓ виразну к╕льк╕сть п╕ксел╕в');
  end;

  { Каталог не повинен м╕стити двох однакових растрових знак╕в або назв. }
  for I := 0 to SystemSymbolCount - 1 do
    for J := I + 1 to SystemSymbolCount - 1 do
    begin
      Check(SystemSymbolName(I) <> SystemSymbolName(J),
        'ун╕кальн╕ укра╖нськ╕ назви: ' + IntToStr(I) + ' / ' + IntToStr(J));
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
        'ун╕кальн╕ силуети: ' + SystemSymbolName(I) + ' / ' +
        SystemSymbolName(J));
    end;

  { Прозор╕ п╕ксел╕ вс╕х 14 знак╕в збер╕гають в╕зерунок п╕д ними. }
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
      'прозорий фон не зм╕ню╓ вм╕ст п╕д знаком: ' + SystemSymbolName(I));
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
      'малювання поважа╓ область часткового кадру: ' + SystemSymbolName(I));
  end;

  { Прозорий кут не стира╓ вже намальований вм╕ст. }
  FrameInit(F, 40, 40);
  FrameSet(F, 4, 4, True);
  DrawSystemSymbol(F, 4, 4, SystemComputer, False);
  Check(FrameGet(F, 4, 4), 'прозорий п╕ксель не зм╕ню╓ попередн╕й фон');

  { Кожна п╕ктограма залиша╓ прозорий одноп╕ксельний периметр. }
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
  { Масштаб 2x ма╓ точно повторювати кожен лог╕чний п╕ксель блоком 2x2. }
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
    Check(ScaleExact, 'масштаб 2x збер╕га╓ форму: ' + SystemSymbolName(I));
  end;

  { ╤нверс╕я кожного знака залиша╓ чорним лише фон поза штрихами. }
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
      '╕нверс╕я без заливки прозорого фону: ' + SystemSymbolName(I));
  end;

  { Кожен знак коректно обр╕за╓ться з ус╕х чотирьох бок╕в кадру. }
  for I := 0 to SystemSymbolCount - 1 do
  begin
    Ink := SystemSymbolInkCount(I);

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, -16, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обр╕зання зл╕ва: ' + SystemSymbolName(I));

    FrameInit(F, 16, 32);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 16, 32);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обр╕зання справа: ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, -16, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обр╕зання згори: ' + SystemSymbolName(I));

    FrameInit(F, 32, 16);
    DrawSystemSymbol(F, 0, 0, I, False);
    BlackCount := CountFramePixels(F, 32, 16);
    Check((BlackCount > 0) and (BlackCount < Ink),
      'обр╕зання знизу: ' + SystemSymbolName(I));
  end;

  { Нев╕домий знак не повинен зм╕нювати кадр. }
  FrameInit(F, 32, 32);
  DrawSystemSymbol(F, 0, 0, -1, False);
  BlackCount := 0;
  for Y := 0 to 31 do
    for X := 0 to 31 do
      if FrameGet(F, X, Y) then
        Inc(BlackCount);
  Check(BlackCount = 0, 'нев╕домий ╕ндекс н╕чого не малю╓');

  { Перев╕рки вставки знак╕в у в╕кно "Налаштування" повернуться разом ╕з нею (PR #1344). }
  WriteLn('vy_system_symbols selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
