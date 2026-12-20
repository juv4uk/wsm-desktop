{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_sysinfo: коментар╕, номер генерац╕╖, назва ядра.

  Модуль не мав перев╕рок. Покрито три чист╕ функц╕╖: зняття
  коментар╕в, розб╕р ╕мен╕ л╕нка генерац╕╖ й назви ядра з п╕дпису.

  Запуск: vy_sysinfo_selftest --selftest }

program vy_sysinfo_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_sysinfo;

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

procedure CheckEq(const Name, Got, Want: string);
begin
  Check(Name, Got = Want, '"' + Got + '" зам╕сть "' + Want + '"');
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_sysinfo_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Коментар╕ ==');

  { Рядки, що повн╕стю складаються з коментаря (;...), зникають; кожен лишений рядок
    завершу╓ться #10. Коментар у к╕нц╕ рядка розбирач S-вираз╕в зн╕ма╓ сам. }
  CheckEq('порожн╕й рядок', SysStripComments(''), '');
  CheckEq('без коментаря лише дода╓ться к╕нець рядка',
    SysStripComments('(ключ значення)'), '(ключ значення)' + #10);
  CheckEq('рядок лише з коментаря зника╓', SysStripComments('; т╕льки коментар'), '');
  CheckEq('коментар з в╕дступом зника╓', SysStripComments('   ; з в╕дступом'), '');
  CheckEq('корисний рядок лиша╓ться, коментар поруч зника╓',
    SysStripComments('; пояснення' + #10 + '(ключ значення)' + #10),
    '(ключ значення)' + #10);
  CheckEq('к╕нець рядка CRLF не заважа╓',
    SysStripComments(#9 + '; c' + #13 + #10 + 'x'), 'x' + #10);

  WriteLn('== Номер генерац╕╖ ==');

  Check('звичайний л╕нк', SysGenNumber('system-123-link') = 123,
    Format('%d', [SysGenNumber('system-123-link')]));
  Check('одиниця', SysGenNumber('system-1-link') = 1);
  Check('нуль', SysGenNumber('system-0-link') = 0);
  Check('без преф╕кса в╕дхиля╓ться', SysGenNumber('123-link') = -1);
  Check('без суф╕кса в╕дхиля╓ться', SysGenNumber('system-123') = -1);
  Check('порожн╕й рядок в╕дхиля╓ться', SysGenNumber('') = -1);
  Check('лише преф╕кс ╕ суф╕кс в╕дхиля╓ться', SysGenNumber('system--link') = -1);
  Check('нечислове в╕дхиля╓ться', SysGenNumber('system-abc-link') = -1);
  Check('см╕ття в╕дхиля╓ться', SysGenNumber('см╕ття') = -1);

  WriteLn('== Назва ядра ==');

  CheckEq('преф╕кс GNU with зн╕ма╓ться',
    KernelFromLabel('GNU with Linux 6.18'), 'Linux 6.18');
  CheckEq('без преф╕кса не зм╕ню╓ться',
    KernelFromLabel('Linux 6.18'), 'Linux 6.18');
  CheckEq('порожн╕й п╕дпис', KernelFromLabel(''), '');
  CheckEq('лише преф╕кс', KernelFromLabel('GNU with '), '');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
