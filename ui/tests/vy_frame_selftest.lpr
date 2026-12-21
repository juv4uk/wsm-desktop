{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_frame: пікселі, межі кадру, клонування.

  Модуль кадру не мав перевірок. Покрито читання й запис пікселя,
  виходи за межі, від'ємні координати, порожній кадр і те, що
  клон не поділяє пам'ять з оригіналом.

  Запуск: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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

var
  F, G: TFrame;
  B: Boolean;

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
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
