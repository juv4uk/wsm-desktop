{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_frame: пікселі, межі кадру, клонування.

  Модуль кадру не мав перевірок. Покрито читання й запис пікселя,
  виходи за межі, від'ємні координати, порожній кадр і те, що
  клон не поділяє пам'ять з оригіналом.

  Запуск: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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

procedure TestScaledPattern;
var
  F: TFrame;
  Scale, X, Y, DX, DY: LongInt;
  Expected, Ok: Boolean;
begin
  Ok := True;
  Scale := 2;
  while Scale <= 4 do
  begin
    FrameInitScaled(F, 8, 8, Scale);
    FillRect(F, 0, 0, 8, 8, PatGray50);
    for Y := 0 to 7 do
      for X := 0 to 7 do
      begin
        Expected := ((PatGray50[Y and 7] shr (7 - (X and 7))) and 1) <> 0;
        for DY := 0 to Scale - 1 do
          for DX := 0 to Scale - 1 do
            if FrameGetPhys(F, X * Scale + DX, Y * Scale + DY) <> Expected then
              Ok := False;
      end;
    Scale := Scale * 2;
  end;
  Check('scaled FillRect repeats logical pattern bits in physical blocks', Ok);
end;

var
  F, G: TFrame;
  B: Boolean;

begin
  { Внутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  Check('запис і читання збігаються', FrameGet(F, 5, 7));
  FrameSet(F, 5, 7, False);
  Check('запис чорного читається як чорне', not FrameGet(F, 5, 7));

  WriteLn('== Межі ==');

  FrameInit(F, 80, 30);
  Check('X за межею відхиляється', not FrameGet(F, 80, 0));
  Check('Y за межею відхиляється', not FrameGet(F, 0, 30));
  Check('від''ємний X відхиляється', not FrameGet(F, -1, 0));
  Check('від''ємний Y відхиляється', not FrameGet(F, 0, -1));
  FrameSet(F, 79, 29, True);
  Check('останній піксель доступний', FrameGet(F, 79, 29));

  FrameSet(F, 80, 0, True);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 0, 30, True);
  Check('запис за межею не валить програму', True);

  WriteLn('== Порожній кадр ==');

  FrameInit(F, 0, 0);
  Check('нульовий кадр не валить програму', True);
  Check('читання з нульового кадру відхиляється', not FrameGet(F, 0, 0));

  WriteLn('== Клон ==');

  FrameInit(F, 20, 10);
  FrameSet(F, 3, 3, True);
  FrameClone(F, G);
  Check('клон має ту саму ширину', FrameW(G) = 20);
  Check('клон має ту саму висоту', FrameH(G) = 10);
  Check('клон відтворює піксель', FrameGet(G, 3, 3));

  FrameSet(G, 3, 3, False);
  Check('зміна клона не зачепила оригінал', FrameGet(F, 3, 3),
    'оригінал змінився разом з клоном');

  WriteLn;
  TestScaledPattern;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
