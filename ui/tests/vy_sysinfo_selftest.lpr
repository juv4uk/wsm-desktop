{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_sysinfo: коментарі, номер генерації, назва ядра.

  Модуль не мав перевірок. Покрито три чисті функції: зняття
  коментарів, розбір імені лінка генерації й назви ядра з підпису.

  Запуск: vy_sysinfo_selftest --selftest }

program vy_sysinfo_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_sysinfo;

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

procedure CheckEq(const Name, Got, Want: string);
begin
  Check(Name, Got = Want, '"' + Got + '" замість "' + Want + '"');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_sysinfo_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Коментарі ==');

  { Рядки, що повністю складаються з коментаря (;...), зникають; кожен лишений рядок
    завершується #10. Коментар у кінці рядка розбирач S-виразів знімає сам. }
  CheckEq('порожній рядок', SysStripComments(''), '');
  CheckEq('без коментаря лише додається кінець рядка',
    SysStripComments('(ключ значення)'), '(ключ значення)' + #10);
  CheckEq('рядок лише з коментаря зникає', SysStripComments('; тільки коментар'), '');
  CheckEq('коментар з відступом зникає', SysStripComments('   ; з відступом'), '');
  CheckEq('корисний рядок лишається, коментар поруч зникає',
    SysStripComments('; пояснення' + #10 + '(ключ значення)' + #10),
    '(ключ значення)' + #10);
  CheckEq('кінець рядка CRLF не заважає',
    SysStripComments(#9 + '; c' + #13 + #10 + 'x'), 'x' + #10);

  WriteLn('== Номер генерації ==');

  Check('звичайний лінк', SysGenNumber('system-123-link') = 123,
    Format('%d', [SysGenNumber('system-123-link')]));
  Check('одиниця', SysGenNumber('system-1-link') = 1, '');
  Check('нуль', SysGenNumber('system-0-link') = 0, '');
  Check('без префікса відхиляється', SysGenNumber('123-link') = -1, '');
  Check('без суфікса відхиляється', SysGenNumber('system-123') = -1, '');
  Check('порожній рядок відхиляється', SysGenNumber('') = -1, '');
  Check('лише префікс і суфікс відхиляється', SysGenNumber('system--link') = -1, '');
  Check('нечислове відхиляється', SysGenNumber('system-abc-link') = -1, '');
  Check('сміття відхиляється', SysGenNumber('сміття') = -1, '');

  WriteLn('== Назва ядра ==');

  CheckEq('префікс GNU with знімається',
    KernelFromLabel('GNU with Linux 6.18'), 'Linux 6.18');
  CheckEq('без префікса не змінюється',
    KernelFromLabel('Linux 6.18'), 'Linux 6.18');
  CheckEq('порожній підпис', KernelFromLabel(''), '');
  CheckEq('лише префікс', KernelFromLabel('GNU with '), '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
