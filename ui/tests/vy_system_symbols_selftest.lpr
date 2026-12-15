{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест системних піктограм 32x32: геометрія, прозорість, інверсія й межі. }
program vy_system_symbols_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_system_symbols, vy_wm, vy_sysinfo;

const
  ExpectedNames: array[0..SystemSymbolCount - 1] of string = (
    'Система', 'Екран', 'Звук', 'Мережа', 'Живлення', 'Сховище',
    'Клавіатура', 'Мова', 'Безпека', 'Оновлення', 'Час', 'Користувачі',
    'Миша', 'Налаштування'
  );

var
  F, Scaled, Other: TFrame;
  Wm: TWm;
  D: TDialog;
  Damage: TRegion;
  Win: TWindow;
  ListId: LongInt;
  Info: TSysInfo;
  Base, IconX, IconY: LongInt;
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
  Failures := 0;

  Check(SystemSymbolSize = 32, 'розмір системних піктограм 32x32');
  Check(SystemSymbolCount = 14, 'кількість системних піктограм');
  Check(SystemSymbolName(SystemComputer) = 'Система', 'назва «Система»');
  Check(SystemSymbolName(SystemLanguage) = 'Мова', 'назва «Мова»');
  Check(SystemSymbolName(SystemUsers) = 'Користувачі', 'назва «Користувачі»');
  Check(SystemSymbolName(SystemSettings) = 'Налаштування', 'назва «Налаштування»');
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
  { Масштаб 2× має точно повторювати кожен логічний піксель блоком 2×2. }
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
    Check(ScaleExact, 'масштаб 2× зберігає форму: ' + SystemSymbolName(I));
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

  { Інтеграція: знак Система справді видно у вікні Налаштування. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmSettingsOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 54;
  Check(FrameGet(F, IconX + 16, IconY + 2),
    'у вікні Налаштування намальовано шестерню 32×32');
  Check(not FrameGet(F, IconX, IconY),
    'прозорий кут інтегрованого знака не заливає фон');

  { Той самий тест для реальної сторінки Екран. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmScreenOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 48;
  Check(FrameGet(F, IconX + 3, IconY + 4),
    'у сторінці Екран намальовано піктограму дисплея');
  Check(not FrameGet(F, IconX, IconY),
    'піктограма дисплея зберігає прозорий кут');

  { І сторінка Клавіатура, з тією самою геометрією полотна. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmKeyboardOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 54;
  Check(FrameGet(F, IconX + 2, IconY + 8),
    'у сторінці Клавіатура намальовано піктограму клавіатури');
  Check(not FrameGet(F, IconX, IconY),
    'піктограма клавіатури зберігає прозорий кут');
  { «Миша»: перевіряємо справжню сторінку налаштувань і прозорість знака. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmMouseOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 16, IconY + 3),
    'сторінка Миша показує окрему піктограму вказівника');
  Check(not FrameGet(F, IconX, IconY),
    'піктограма Миша зберігає прозорий кут');

  { Годинник — справжня сторінка «Дата й час», без тестових файлів. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmClockOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 16, IconY + 4),
    'на сторінці Дата й час видно системний годинник');
  Check(not FrameGet(F, IconX, IconY),
    'годинник зберігає прозорий кут');

  { Сторінка «Система»: підставляємо готову помилку, без читання диска. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  FillChar(Info, SizeOf(Info), 0);
  WmSystemShow(Wm, Info, 'тестова відмова читання', Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 2, IconY + 5),
    'на сторінці Система видно системний знак');
  Check(not FrameGet(F, IconX, IconY),
    'системний знак зберігає прозорий кут');
  { Сторінка керування правами агентів використовує знак Безпека. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  WmAccessOpen(Wm, Damage);
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 16, IconY + 3),
    'на сторінці Доступ агентів намальовано щит Безпека');
  Check(not FrameGet(F, IconX, IconY),
    'щит Безпека зберігає прозорий кут');
  { Стіл: знак дисплея зліва від параметрів вигляду. }
  SetLength(Damage, 0);
  WmInit(Wm, 800, 600);
  WmDeskOpen(Wm, Damage);
  FrameInit(F, 800, 600);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 3, IconY + 4),
    'сторінка Стіл показує знак дисплея');
  Check(not FrameGet(F, IconX, IconY),
    'знак дисплея на сторінці Стіл має прозорий кут');

  { Мережа: синтетичний діалог зберігає UI-тест незалежним від хостових інтерфейсів. }
  SetLength(Damage, 0);
  WmInit(Wm, 320, 240);
  DlgInit(D);
  DlgLabel(D, 46, 6, 'Мережеві пристрої');
  ListId := DlgList(D, 46, 16, 210, 34);
  DlgListAdd(D, ListId, 'eth0 — тест');
  Check(WmAddDialog(Wm, 28, 40, 264, 104, @D, 'Мережа', 0),
    'тестова сторінка Мережа відкривається');
  FrameInit(F, 320, 240);
  WmPaintAll(Wm, F);
  Win := Wm.Win[Wm.Count - 1];
  Base := Win.Y + TitleH;
  IconX := Win.X + 8;
  IconY := Base + 16;
  Check(FrameGet(F, IconX + 16, IconY + 8),
    'сторінка Мережа показує вузли мережі');
  Check(not FrameGet(F, IconX, IconY),
    'знак Мережа зберігає прозорий кут');

  WriteLn('vy_system_symbols selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
