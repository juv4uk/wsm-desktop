{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка геометр╕╖ лог╕чного полотна й таймера п╕дтвердження екрана.
  Перев╕ря╓ чист╕ функц╕╖ vy_screen без доступу до екрана, файл╕в або обладнання.
}
program vy_screen_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_screen;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

procedure CheckInt(const Name: string; Actual, Expected: LongInt);
begin
  Check(Name + ' (отримано ' + IntToStr(Actual) +
    ', оч╕кувалося ' + IntToStr(Expected) + ')', Actual = Expected);
end;

procedure CheckText(const Name, Actual, Expected: string);
begin
  Check(Name + ' (отримано "' + Actual +
    '", оч╕кувалося "' + Expected + '")', Actual = Expected);
end;

procedure CheckCanvasBoundaries(Canvas: LongInt);
var
  W, H: LongInt;
begin
  W := CanvasWidths[Canvas];
  H := CanvasHeights[Canvas];

  CheckInt('полотно ' + IntToStr(Canvas) + ': точний розм╕р да╓ x1',
    ScreenFitScale(Canvas, W, H), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': подв╕йний розм╕р да╓ x2',
    ScreenFitScale(Canvas, W * 2, H * 2), 2);
  CheckInt('полотно ' + IntToStr(Canvas) + ': чотириразовий розм╕р да╓ x4',
    ScreenFitScale(Canvas, W * ScaleMax, H * ScaleMax), ScaleMax);

  CheckInt('полотно ' + IntToStr(Canvas) + ': ширина на п╕ксель менша за x1',
    ScreenFitScale(Canvas, W - 1, H), 0);
  CheckInt('полотно ' + IntToStr(Canvas) + ': висота на п╕ксель менша за x1',
    ScreenFitScale(Canvas, W, H - 1), 0);
  CheckInt('полотно ' + IntToStr(Canvas) + ': ширина на п╕ксель менша за x2',
    ScreenFitScale(Canvas, W * 2 - 1, H * 2), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': висота на п╕ксель менша за x2',
    ScreenFitScale(Canvas, W * 2, H * 2 - 1), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': один п╕ксель запасу над x2',
    ScreenFitScale(Canvas, W * 2 + 1, H * 2 + 1), 2);
end;

var
  Cfg: TScreenCfg;
  I, DefaultCanvas: LongInt;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('== Типова конф╕гурац╕я ==');
  DefaultCanvas := ScreenDefaultCanvas;
  Check('типове полотно в межах CanvasCount',
    (DefaultCanvas >= 0) and (DefaultCanvas < CanvasCount));
  ScreenCfgDefault(Cfg);
  CheckInt('ScreenCfgDefault зада╓ полотно зб╕рки',
    Cfg.Canvas, DefaultCanvas);
  CheckInt('ScreenCfgDefault зада╓ автоматичний масштаб',
    Cfg.ScaleSel, ScaleAuto);
  CheckInt('глобальна конф╕гурац╕я ма╓ типове полотно',
    ScreenCfg.Canvas, DefaultCanvas);
  CheckInt('глобальна конф╕гурац╕я ма╓ автоматичний масштаб',
    ScreenCfg.ScaleSel, ScaleAuto);

  WriteLn('== Геометр╕я кожного полотна ==');
  for I := 0 to CanvasCount - 1 do
    CheckCanvasBoundaries(I);

  WriteLn('== Хибна й недостатня геометр╕я ==');
  CheckInt('в╕д''╓мний ╕ндекс полотна в╕дхиля╓ться',
    ScreenFitScale(-1, 1920, 1080), 0);
  CheckInt('╕ндекс п╕сля останнього полотна в╕дхиля╓ться',
    ScreenFitScale(CanvasCount, 1920, 1080), 0);
  CheckInt('нульова ширина не вм╕щу╓ полотно',
    ScreenFitScale(0, 0, 1080), 0);
  CheckInt('нульова висота не вм╕щу╓ полотно',
    ScreenFitScale(0, 1920, 0), 0);
  CheckInt('в╕д''╓мна ширина не вм╕щу╓ полотно',
    ScreenFitScale(0, -1, 1080), 0);
  CheckInt('в╕д''╓мна висота не вм╕щу╓ полотно',
    ScreenFitScale(0, 1920, -1), 0);
  CheckInt('вузький екран обмежу╓ масштаб за шириною',
    ScreenFitScale(0, 960, 540), 2);
  CheckInt('низький екран обмежу╓ масштаб за висотою',
    ScreenFitScale(0, 1920, 270), 1);
  CheckInt('дуже великий екран не переповню╓ пром╕жне д╕лення',
    ScreenFitScale(0, High(LongInt), High(LongInt)),
    High(LongInt) div CanvasWidths[0]);

  WriteLn('== Виб╕р фактичного масштабу ==');
  Cfg.Canvas := 0;
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('автоматичний масштаб бере найб╕льший доступний',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  CheckInt('automatic scale is capped at x4 on a 2560x1600 GOP mode',
    ScreenEffectiveScale(Cfg, 2560, 1600), 4);
  Cfg.ScaleSel := 1;
  CheckInt('примусовий x1 збер╕га╓ться',
    ScreenEffectiveScale(Cfg, 1920, 1080), 1);
  Cfg.ScaleSel := 2;
  CheckInt('примусовий x2 збер╕га╓ться',
    ScreenEffectiveScale(Cfg, 1920, 1080), 2);
  Cfg.ScaleSel := 4;
  CheckInt('примусовий x4 збер╕га╓ться',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 3;
  CheckInt('примусовий масштаб зменшу╓ться до доступного',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := -1;
  CheckInt('в╕д''╓мний виб╕р поверта╓ться до доступного масштабу',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('недостатн╕й екран да╓ нульовий фактичний масштаб',
    ScreenEffectiveScale(Cfg, 479, 270), 0);
  Cfg.Canvas := CanvasCount;
  Cfg.ScaleSel := 1;
  CheckInt('хибний ╕ндекс полотна да╓ нульовий фактичний масштаб',
    ScreenEffectiveScale(Cfg, 1920, 1080), 0);

  WriteLn('== Зворотний в╕дл╕к п╕дтвердження ==');
  CheckInt('р╕вно на дедлайн╕ - час вичерпано',
    ScreenRevertSeconds(1000, 1000), 0);
  CheckInt('п╕сля дедлайну - час вичерпано',
    ScreenRevertSeconds(1001, 1000), 0);
  CheckInt('одна м╕л╕секунда залишку округлю╓ться вгору',
    ScreenRevertSeconds(1000, 1001), 1);
  CheckInt('999 м╕л╕секунд залишку - одна секунда',
    ScreenRevertSeconds(1000, 1999), 1);
  CheckInt('р╕вно 1000 м╕л╕секунд - одна секунда',
    ScreenRevertSeconds(1000, 2000), 1);
  CheckInt('1001 м╕л╕секунда - дв╕ секунди',
    ScreenRevertSeconds(1000, 2001), 2);
  CheckInt('р╕вно дв╕ секунди - дв╕ секунди',
    ScreenRevertSeconds(1000, 3000), 2);
  CheckInt('понад дв╕ секунди округлю╓ться вгору',
    ScreenRevertSeconds(1000, 3001), 3);
  CheckInt('в╕дл╕к коректний для в╕д''╓мних часових м╕ток',
    ScreenRevertSeconds(-1000, 0), 1);
  CheckInt('в╕дл╕к коректний б╕ля нижньо╖ меж╕ Int64',
    ScreenRevertSeconds(Low(Int64), Low(Int64) + 1000), 1);
  CheckInt('в╕дл╕к коректний б╕ля верхньо╖ меж╕ Int64',
    ScreenRevertSeconds(High(Int64) - 1000, High(Int64)), 1);

  WriteLn('== Назви вибору масштабу ==');
  CheckText('автоматичний масштаб ма╓ укра╖нську назву',
    ScaleSelName(ScaleAuto), 'Авто');
  for I := 1 to ScaleMax do
    CheckText('назва примусового масштабу x' + IntToStr(I),
      ScaleSelName(I), 'x' + IntToStr(I));

  WriteLn('Перев╕рок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SCREEN_SELFTEST_OK');
end.
