{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_shepherd: збалансован╕сть ╕ розб╕р S-вираз╕в.

  Модуль не мав перев╕рок. Покрито дужковий баланс ╕ розб╕р
  S-вираз╕в на хибних входах: незакрит╕, зайв╕, вкладен╕,
  порожн╕.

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_shepherd_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Дужковий баланс ==');

  Check('порожн╕ дужки збалансован╕', SxBalanced('()'));
  Check('одна пара з вм╕стом', SxBalanced('(a)'));
  Check('вкладен╕ збалансован╕', SxBalanced('(a (b) c)'));
  Check('глибоко вкладен╕', SxBalanced('(((a)))'));
  Check('дв╕ пари посп╕ль', SxBalanced('(a) (b)'));

  Check('в╕дкрита дужка без пари', not SxBalanced('('));
  Check('закрита дужка без пари', not SxBalanced(')'));
  Check('браку╓ закривно╖', not SxBalanced('(a (b)'));
  { Зайва закривна завершу╓ читання в╕дпов╕д╕ (чекати дал╕ нема чого), а в╕дхиля╓ ╖╖ розб╕р. }
  Check('зайва закривна завершу╓ читання', SxBalanced('a) (b)'));
  Check('браку╓ в╕дкривно╖: розб╕р в╕дхиля╓', SxParse('a) (b)', T) <> '');
  Check('зайва закривна: розб╕р в╕дхиля╓', SxParse('(a))', T) <> '');
  Check('зайва в╕дкривна', not SxBalanced('((a)'));

  WriteLn('== Розб╕р S-вираз╕в ==');

  Err := SxParse('', T);
  Check('порожн╕й текст в╕дхилено', Err <> '', 'помилки не було');

  Err := SxParse('(', T);
  Check('незакрита дужка в╕дхилена', Err <> '', 'помилки не було');

  Err := SxParse(')', T);
  Check('зайва закривна в╕дхилена', Err <> '', 'помилки не було');

  Err := SxParse('(a (b)', T);
  Check('вкладена незакрита в╕дхилена', Err <> '', 'помилки не було');

  Ok := (SxParse('()', T) = '');
  Check('порожн╕й список розбира╓ться', Ok);

  Ok := (SxParse('(a)', T) = '');
  Check('список з елементом розбира╓ться', Ok);

  Ok := (SxParse('(a (b) c)', T) = '');
  Check('вкладений список розбира╓ться', Ok);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
