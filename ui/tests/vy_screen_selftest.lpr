{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка геометрії логічного полотна й таймера підтвердження екрана.
  Перевіряє чисті функції vy_screen без доступу до екрана, файлів або обладнання.
}
program vy_screen_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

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
    ', очікувалося ' + IntToStr(Expected) + ')', Actual = Expected);
end;

procedure CheckText(const Name, Actual, Expected: string);
begin
  Check(Name + ' (отримано «' + Actual +
    '», очікувалося «' + Expected + '»)', Actual = Expected);
end;

procedure CheckCanvasBoundaries(Canvas: LongInt);
var
  W, H: LongInt;
begin
  W := CanvasWidths[Canvas];
  H := CanvasHeights[Canvas];

  CheckInt('полотно ' + IntToStr(Canvas) + ': точний розмір дає x1',
    ScreenFitScale(Canvas, W, H), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': подвійний розмір дає x2',
    ScreenFitScale(Canvas, W * 2, H * 2), 2);
  CheckInt('полотно ' + IntToStr(Canvas) + ': чотириразовий розмір дає x4',
    ScreenFitScale(Canvas, W * ScaleMax, H * ScaleMax), ScaleMax);

  CheckInt('полотно ' + IntToStr(Canvas) + ': ширина на піксель менша за x1',
    ScreenFitScale(Canvas, W - 1, H), 0);
  CheckInt('полотно ' + IntToStr(Canvas) + ': висота на піксель менша за x1',
    ScreenFitScale(Canvas, W, H - 1), 0);
  CheckInt('полотно ' + IntToStr(Canvas) + ': ширина на піксель менша за x2',
    ScreenFitScale(Canvas, W * 2 - 1, H * 2), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': висота на піксель менша за x2',
    ScreenFitScale(Canvas, W * 2, H * 2 - 1), 1);
  CheckInt('полотно ' + IntToStr(Canvas) + ': один піксель запасу над x2',
    ScreenFitScale(Canvas, W * 2 + 1, H * 2 + 1), 2);
end;

var
  Cfg: TScreenCfg;
  I, DefaultCanvas: LongInt;
begin
  WriteLn('== Типова конфігурація ==');
  DefaultCanvas := ScreenDefaultCanvas;
  Check('типове полотно в межах CanvasCount',
    (DefaultCanvas >= 0) and (DefaultCanvas < CanvasCount));
  ScreenCfgDefault(Cfg);
  CheckInt('ScreenCfgDefault задає полотно збірки',
    Cfg.Canvas, DefaultCanvas);
  CheckInt('ScreenCfgDefault задає автоматичний масштаб',
    Cfg.ScaleSel, ScaleAuto);
  CheckInt('глобальна конфігурація має типове полотно',
    ScreenCfg.Canvas, DefaultCanvas);
  CheckInt('глобальна конфігурація має автоматичний масштаб',
    ScreenCfg.ScaleSel, ScaleAuto);

  WriteLn('== Геометрія кожного полотна ==');
  for I := 0 to CanvasCount - 1 do
    CheckCanvasBoundaries(I);

  WriteLn('== Хибна й недостатня геометрія ==');
  CheckInt('від''ємний індекс полотна відхиляється',
    ScreenFitScale(-1, 1920, 1080), 0);
  CheckInt('індекс після останнього полотна відхиляється',
    ScreenFitScale(CanvasCount, 1920, 1080), 0);
  CheckInt('нульова ширина не вміщує полотно',
    ScreenFitScale(0, 0, 1080), 0);
  CheckInt('нульова висота не вміщує полотно',
    ScreenFitScale(0, 1920, 0), 0);
  CheckInt('від''ємна ширина не вміщує полотно',
    ScreenFitScale(0, -1, 1080), 0);
  CheckInt('від''ємна висота не вміщує полотно',
    ScreenFitScale(0, 1920, -1), 0);
  CheckInt('вузький екран обмежує масштаб за шириною',
    ScreenFitScale(0, 960, 540), 2);
  CheckInt('низький екран обмежує масштаб за висотою',
    ScreenFitScale(0, 1920, 270), 1);
  CheckInt('дуже великий екран не переповнює проміжне ділення',
    ScreenFitScale(0, High(LongInt), High(LongInt)),
    High(LongInt) div CanvasWidths[0]);

  WriteLn('== Вибір фактичного масштабу ==');
  Cfg.Canvas := 0;
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('автоматичний масштаб бере найбільший доступний',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 1;
  CheckInt('примусовий x1 зберігається',
    ScreenEffectiveScale(Cfg, 1920, 1080), 1);
  Cfg.ScaleSel := 2;
  CheckInt('примусовий x2 зберігається',
    ScreenEffectiveScale(Cfg, 1920, 1080), 2);
  Cfg.ScaleSel := 4;
  CheckInt('примусовий x4 зберігається',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 3;
  CheckInt('примусовий масштаб зменшується до доступного',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := -1;
  CheckInt('від''ємний вибір повертається до доступного масштабу',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('недостатній екран дає нульовий фактичний масштаб',
    ScreenEffectiveScale(Cfg, 479, 270), 0);
  Cfg.Canvas := CanvasCount;
  Cfg.ScaleSel := 1;
  CheckInt('хибний індекс полотна дає нульовий фактичний масштаб',
    ScreenEffectiveScale(Cfg, 1920, 1080), 0);

  WriteLn('== Зворотний відлік підтвердження ==');
  CheckInt('рівно на дедлайні — час вичерпано',
    ScreenRevertSeconds(1000, 1000), 0);
  CheckInt('після дедлайну — час вичерпано',
    ScreenRevertSeconds(1001, 1000), 0);
  CheckInt('одна мілісекунда залишку округлюється вгору',
    ScreenRevertSeconds(1000, 1001), 1);
  CheckInt('999 мілісекунд залишку — одна секунда',
    ScreenRevertSeconds(1000, 1999), 1);
  CheckInt('рівно 1000 мілісекунд — одна секунда',
    ScreenRevertSeconds(1000, 2000), 1);
  CheckInt('1001 мілісекунда — дві секунди',
    ScreenRevertSeconds(1000, 2001), 2);
  CheckInt('рівно дві секунди — дві секунди',
    ScreenRevertSeconds(1000, 3000), 2);
  CheckInt('понад дві секунди округлюється вгору',
    ScreenRevertSeconds(1000, 3001), 3);
  CheckInt('відлік коректний для від''ємних часових міток',
    ScreenRevertSeconds(-1000, 0), 1);
  CheckInt('відлік коректний біля нижньої межі Int64',
    ScreenRevertSeconds(Low(Int64), Low(Int64) + 1000), 1);
  CheckInt('відлік коректний біля верхньої межі Int64',
    ScreenRevertSeconds(High(Int64) - 1000, High(Int64)), 1);

  WriteLn('== Назви полотен ==');
  CheckText('мале полотно має сталий підпис',
    CanvasNames[0], '480 x 270 (крупно)');
  CheckText('стандартне полотно має сталий підпис',
    CanvasNames[1], '960 x 540 (стандарт)');
  CheckText('велике полотно має сталий підпис',
    CanvasNames[2], '1920 x 1080 (дрібно)');
  Check('усі назви полотен вміщуються в тип',
    (Length(CanvasNames[0]) <= ScreenLabelMaxBytes) and
    (Length(CanvasNames[1]) <= ScreenLabelMaxBytes) and
    (Length(CanvasNames[2]) <= ScreenLabelMaxBytes));

  WriteLn('== Назви вибору масштабу ==');
  CheckText('автоматичний масштаб має українську назву',
    ScaleSelName(ScaleAuto), 'Авто');
  Check('підпис автоматичного масштабу вміщується',
    Length(ScaleSelName(ScaleAuto)) <= ScreenLabelMaxBytes);
  for I := 1 to ScaleMax do
    begin
      CheckText('назва примусового масштабу x' + IntToStr(I),
        ScaleSelName(I), 'x' + IntToStr(I));
      Check('підпис масштабу вміщується',
        Length(ScaleSelName(I)) <= ScreenLabelMaxBytes);
    end;

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SCREEN_SELFTEST_OK');
end.
