{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_shepherd: збалансованість і розбір S-виразів.

  Модуль не мав перевірок. Покрито дужковий баланс і розбір
  S-виразів на хибних входах: незакриті, зайві, вкладені,
  порожні.

  Запуск: vy_shepherd_selftest --selftest }

program vy_shepherd_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_shepherd;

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
  T: TSxTree;
  Err: string;
  Ok: Boolean;

begin
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('÷икористання: vy_shepherd_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Дужковий баланс ==');

  Check('порожні дужки збалансовані', SxBalanced('()'));
  Check('одна пара з вмістом', SxBalanced('(a)'));
  Check('вкладені збалансовані', SxBalanced('(a (b) c)'));
  Check('глибоко вкладені', SxBalanced('(((a)))'));
  Check('дві пари поспіль', SxBalanced('(a) (b)'));

  Check('відкрита дужка без пари', not SxBalanced('('));
  Check('закрита дужка без пари', not SxBalanced(')'));
  Check('бракує закривної', not SxBalanced('(a (b)'));
  { Зайва закривна завершує читання відповіді (чекати далі нема чого), а відхиляє її розбір. }
  Check('зайва закривна завершує читання', SxBalanced('a) (b)'));
  Check('бракує відкривної: розбір відхиляє', SxParse('a) (b)', T) <> '');
  Check('зайва закривна: розбір відхиляє', SxParse('(a))', T) <> '');
  Check('зайва відкривна', not SxBalanced('((a)'));

  WriteLn('== Розбір S-виразів ==');

  Err := SxParse('', T);
  Check('порожній текст відхилено', Err <> '', 'помилки не було');

  Err := SxParse('(', T);
  Check('незакрита дужка відхилена', Err <> '', 'помилки не було');

  Err := SxParse(')', T);
  Check('зайва закривна відхилена', Err <> '', 'помилки не було');

  Err := SxParse('(a (b)', T);
  Check('вкладена незакрита відхилена', Err <> '', 'помилки не було');

  Ok := (SxParse('()', T) = '');
  Check('порожній список розбирається', Ok);

  Ok := (SxParse('(a)', T) = '');
  Check('список з елементом розбирається', Ok);

  Ok := (SxParse('(a (b) c)', T) = '');
  Check('вкладений список розбирається', Ok);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
