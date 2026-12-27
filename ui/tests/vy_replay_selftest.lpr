{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_replay: хибні рядки, порожній вхід, збереження стану.

  Модуль мав 53 рядки й жодної перевірки. Тест зосереджений на тому,
  що можна довести без фреймбуфера: розбір рядка, відмова на хиби,
  незмінність покажчика при помилці.

  Запуск: vy_replay_selftest --selftest }

program vy_replay_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_wm, vy_frame, vy_replay, vy_wm_core;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

var
  Wm: TWm;
  F: TFrame;
  PX, PY: LongInt;
  Err: string;
  Long: string;
  i: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_replay_selftest --selftest');
    Halt(2);
  end;

  WmInit(Wm, 80, 30);
  FrameInit(F, 80, 30);
  PX := 10;
  PY := 20;

  WriteLn('== Хибні входи ==');

  Err := ReplayLine(Wm, F, PX, PY, '');
  Check('порожній рядок пропускається', Err = '', Err);

  Err := ReplayLine(Wm, F, PX, PY, '   ');
  Check('рядок із пробілів пропускається', Err = '', Err);

  Err := ReplayLine(Wm, F, PX, PY, 'ЦЕ НЕ КОМАНДА');
  Check('невідома команда відхилена', Err <> '', 'помилки не було');

  Err := ReplayLine(Wm, F, PX, PY, 'Q');
  Check('одна літера відхилена', Err <> '', 'помилки не було');

  Err := ReplayLine(Wm, F, PX, PY, 'M');
  Check('команда без аргументів відхилена', Err <> '', 'помилки не було');

  WriteLn('== Покажчик при помилці ==');

  PX := 10;
  PY := 20;
  Err := ReplayLine(Wm, F, PX, PY, 'сміття');
  Check('покажчик X не зсунувся при помилці', PX = 10, Format('X=%d', [PX]));
  Check('покажчик Y не зсунувся при помилці', PY = 20, Format('Y=%d', [PY]));

  WriteLn('== Довгий рядок ==');

  SetLength(Long, 0);
  for i := 1 to 4000 do
    Long := Long + 'Z';
  Err := ReplayLine(Wm, F, PX, PY, Long);
  Check('дуже довгий рядок не валить програму', True);
  Check('дуже довгий рядок відхилено', Err <> '', 'помилки не було');

  WriteLn('== Повторні виклики ==');

  PX := 0;
  PY := 0;
  Err := ReplayLine(Wm, F, PX, PY, 'сміття');
  Err := ReplayLine(Wm, F, PX, PY, 'сміття');
  Check('два хибні виклики поспіль не валять програму', True);
  Check('стан після двох помилок незмінний', (PX = 0) and (PY = 0));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
