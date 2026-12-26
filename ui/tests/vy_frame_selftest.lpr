{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_frame: пікселі, межі кадру, клонування та растр LineF.

  Модуль кадру не мав перевірок. Покрито читання й запис пікселя,
  виходи за межі, від'ємні координати, порожній кадр, незалежність клона
  та точний фізичний растр ліній для масштабів 1, 2 і 4.

  Запуск: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

var
  F, G: TFrame;
  B: Boolean;

procedure CheckLineRaster(const Name: string; Scale,
  X1, Y1, X2, Y2: LongInt; const Expected: array of LongInt);
var
  X, Y, I: LongInt;
  ActualCount, MismatchCount: LongInt;
  FirstX, FirstY: LongInt;
  ActualBlack, ExpectedBlack: Boolean;
begin
  FrameInitScaled(F, 10, 10, Scale);
  LineF(F, X1, Y1, X2, Y2, True);

  ActualCount := 0;
  MismatchCount := 0;
  FirstX := -1;
  FirstY := -1;

  { Перевіряємо кожен фізичний піксель: еталон ловить і зниклі,
    і зайві точки. FrameGet тут не підходить, бо читає лише один
    фізичний піксель логічної комірки. }
  for Y := 0 to F.Height - 1 do
    for X := 0 to F.Width - 1 do
    begin
      ActualBlack := FrameGetPhys(F, X, Y);
      if ActualBlack then
        Inc(ActualCount);

      ExpectedBlack := False;
      for I := 0 to (Length(Expected) div 2) - 1 do
        if (Expected[I * 2] = X) and (Expected[I * 2 + 1] = Y) then
        begin
          ExpectedBlack := True;
          Break;
        end;

      if ActualBlack <> ExpectedBlack then
      begin
        if MismatchCount = 0 then
        begin
          FirstX := X;
          FirstY := Y;
        end;
        Inc(MismatchCount);
      end;
    end;

  Check(Name, (MismatchCount = 0) and
    (ActualCount = Length(Expected) div 2),
    Format('mismatches=%d pixels=%d/%d first=(%d,%d)',
      [MismatchCount, ActualCount, Length(Expected) div 2, FirstX, FirstY]));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_frame_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Розміри ==');

  FrameInit(F, 80, 30);
  Check('ширина збережена', FrameW(F) = 80, Format('%d', [FrameW(F)]));
  Check('висота збережена', FrameH(F) = 30, Format('%d', [FrameH(F)]));

  WriteLn('== Пікселі ==');

  FrameInit(F, 80, 30);
  FrameSet(F, 5, 7, True);
  Check('запис і читання збігаються', FrameGet(F, 5, 7), '');
  FrameSet(F, 5, 7, False);
  Check('запис чорного читається як чорне', not FrameGet(F, 5, 7), '');

  WriteLn('== Межі ==');

  FrameInit(F, 80, 30);
  Check('X за межею відхиляється', not FrameGet(F, 80, 0), '');
  Check('Y за межею відхиляється', not FrameGet(F, 0, 30), '');
  Check('від''ємний X відхиляється', not FrameGet(F, -1, 0), '');
  Check('від''ємний Y відхиляється', not FrameGet(F, 0, -1), '');
  FrameSet(F, 79, 29, True);
  Check('останній піксель доступний', FrameGet(F, 79, 29), '');

  FrameSet(F, 80, 0, True);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 0, 30, True);
  Check('запис за межею не валить програму', True, '');

  WriteLn('== Порожній кадр ==');

  FrameInit(F, 0, 0);
  Check('нульовий кадр не валить програму', True, '');
  Check('читання з нульового кадру відхиляється', not FrameGet(F, 0, 0), '');

  WriteLn('== Клон ==');

  FrameInit(F, 20, 10);
  FrameSet(F, 3, 3, True);
  FrameClone(F, G);
  Check('клон має ту саму ширину', FrameW(G) = 20, '');
  Check('клон має ту саму висоту', FrameH(G) = 10, '');
  Check('клон відтворює піксель', FrameGet(G, 3, 3), '');

  FrameSet(G, 3, 3, False);
  Check('зміна клона не зачепила оригінал', FrameGet(F, 3, 3),
    'оригінал змінився разом з клоном');

  WriteLn('== LineF: фізичні пікселі Scale 1 ==');
  CheckLineRaster('Scale 1: полога лінія з обома кінцями',
    1, 1, 1, 4, 2, [1, 1, 2, 1, 3, 2, 4, 2]);
  CheckLineRaster('Scale 1: крута лінія з обома кінцями',
    1, 1, 1, 2, 4, [1, 1, 1, 2, 2, 3, 2, 4]);
  CheckLineRaster('Scale 1: горизонтальна лінія',
    1, 1, 2, 4, 2, [1, 2, 2, 2, 3, 2, 4, 2]);
  CheckLineRaster('Scale 1: лінія нульової довжини',
    1, 5, 5, 5, 5, [5, 5]);

  WriteLn('== LineF: фізичні пікселі Scale 2 ==');
  CheckLineRaster('Scale 2: полога лінія з обома кінцями',
    2, 1, 1, 4, 2, [3, 3, 4, 3, 5, 3, 6, 4, 7, 4, 8, 4]);
  CheckLineRaster('Scale 2: крута лінія з обома кінцями',
    2, 1, 1, 2, 4, [3, 3, 3, 4, 3, 5, 4, 6, 4, 7, 4, 8]);
  CheckLineRaster('Scale 2: горизонтальна лінія',
    2, 1, 2, 4, 2,
    [3, 4, 4, 4, 5, 4, 6, 4, 7, 4, 8, 4,
     3, 5, 4, 5, 5, 5, 6, 5, 7, 5, 8, 5]);
  CheckLineRaster('Scale 2: нульова довжина не дає фізичних пікселів',
    2, 5, 5, 5, 5, []);

  WriteLn('== LineF: фізичні пікселі Scale 4 ==');
  CheckLineRaster('Scale 4: полога лінія з обома кінцями',
    4, 1, 1, 4, 2,
    [5, 5, 6, 5, 7, 5,
     5, 6, 6, 6, 7, 6, 8, 6, 9, 6, 10, 6,
     7, 7, 8, 7, 9, 7, 10, 7, 11, 7, 12, 7, 13, 7,
     10, 8, 11, 8, 12, 8, 13, 8, 14, 8, 15, 8, 16, 8,
     13, 9, 14, 9, 15, 9, 16, 9, 17, 9, 18, 9,
     16, 10, 17, 10, 18, 10]);
  CheckLineRaster('Scale 4: крута лінія з обома кінцями',
    4, 1, 1, 2, 4,
    [5, 5, 6, 5,
     5, 6, 6, 6,
     5, 7, 6, 7, 7, 7,
     6, 8, 7, 8,
     6, 9, 7, 9,
     6, 10, 7, 10, 8, 10,
     7, 11, 8, 11,
     7, 12, 8, 12,
     7, 13, 8, 13, 9, 13,
     8, 14, 9, 14,
     8, 15, 9, 15,
     8, 16, 9, 16, 10, 16,
     9, 17, 10, 17,
     9, 18, 10, 18]);
  CheckLineRaster('Scale 4: горизонтальна лінія',
    4, 1, 2, 4, 2,
    [5, 9, 6, 9, 7, 9, 8, 9, 9, 9, 10, 9, 11, 9,
     12, 9, 13, 9, 14, 9, 15, 9, 16, 9, 17, 9, 18, 9,
     5, 10, 6, 10, 7, 10, 8, 10, 9, 10, 10, 10, 11, 10,
     12, 10, 13, 10, 14, 10, 15, 10, 16, 10, 17, 10, 18, 10]);
  CheckLineRaster('Scale 4: лінія нульової довжини',
    4, 5, 5, 5, 5, [21, 21, 22, 21, 21, 22, 22, 22]);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
