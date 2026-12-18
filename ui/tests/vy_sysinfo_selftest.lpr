{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_sysinfo: коментар╕, номер генерац╕╖, назва ядра.

  Модуль не мав перев╕рок. Покрито три чист╕ функц╕╖: зняття
  коментар╕в, розб╕р ╕мен╕ л╕нка генерац╕╖ й назви ядра з п╕дпису.

  Запуск: vy_sysinfo_selftest --selftest }

program vy_sysinfo_selftest;

{$mode objfpc}{$H+}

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
  Check(Name, Got = Want, '"' + Got + '" '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' "' + Want + '"');
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_sysinfo_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$EB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$A6' ==');

  { Рядки, що повн╕стю складаються з коментаря (;...), зникають; кожен лишений рядок
    завершу╓ться #10. Коментар у к╕нц╕ рядка розбирач S-вираз╕в зн╕ма╓ сам. }
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', SysStripComments(''), '');
  CheckEq(#$C2#$C5#$DA' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$D1' '#$CC#$C9#$DB#$C5' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CB#$A6#$CE#$C5#$C3#$D8' '#$D2#$D1#$C4#$CB#$C1'',
    SysStripComments('('#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1')'), '('#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1')' + #10);
  CheckEq(#$D2#$D1#$C4#$CF#$CB' '#$CC#$C9#$DB#$C5' '#$DA' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$D1' '#$DA#$CE#$C9#$CB#$C1#$A4'', SysStripComments('; '#$D4#$A6#$CC#$D8#$CB#$C9' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2''), '');
  CheckEq(#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2' '#$DA' '#$D7#$A6#$C4#$D3#$D4#$D5#$D0#$CF#$CD' '#$DA#$CE#$C9#$CB#$C1#$A4'', SysStripComments('   ; '#$DA' '#$D7#$A6#$C4#$D3#$D4#$D5#$D0#$CF#$CD''), '');
  CheckEq(#$CB#$CF#$D2#$C9#$D3#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2' '#$D0#$CF#$D2#$D5#$DE' '#$DA#$CE#$C9#$CB#$C1#$A4'',
    SysStripComments('; '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1'' + #10 + '('#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1')' + #10),
    '('#$CB#$CC#$C0#$DE' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1')' + #10);
  CheckEq(#$CB#$A6#$CE#$C5#$C3#$D8' '#$D2#$D1#$C4#$CB#$C1' CRLF '#$CE#$C5' '#$DA#$C1#$D7#$C1#$D6#$C1#$A4'',
    SysStripComments(#9 + '; c' + #13 + #10 + 'x'), 'x' + #10);

  WriteLn('== '#$EE#$CF#$CD#$C5#$D2' '#$C7#$C5#$CE#$C5#$D2#$C1#$C3#$A6#$A7' ==');

  Check(#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$CC#$A6#$CE#$CB'', SysGenNumber('system-123-link') = 123,
    Format('%d', [SysGenNumber('system-123-link')]));
  Check(#$CF#$C4#$C9#$CE#$C9#$C3#$D1'', SysGenNumber('system-1-link') = 1);
  Check(#$CE#$D5#$CC#$D8'', SysGenNumber('system-0-link') = 0);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber('123-link') = -1);
  Check(#$C2#$C5#$DA' '#$D3#$D5#$C6#$A6#$CB#$D3#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber('system-123') = -1);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber('') = -1);
  Check(#$CC#$C9#$DB#$C5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$A6' '#$D3#$D5#$C6#$A6#$CB#$D3' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber('system--link') = -1);
  Check(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber('system-abc-link') = -1);
  Check(#$D3#$CD#$A6#$D4#$D4#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SysGenNumber(#$D3#$CD#$A6#$D4#$D4#$D1'') = -1);

  WriteLn('== '#$EE#$C1#$DA#$D7#$C1' '#$D1#$C4#$D2#$C1' ==');

  CheckEq(#$D0#$D2#$C5#$C6#$A6#$CB#$D3' GNU with '#$DA#$CE#$A6#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    KernelFromLabel('GNU with Linux 6.18'), 'Linux 6.18');
  CheckEq(#$C2#$C5#$DA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'',
    KernelFromLabel('Linux 6.18'), 'Linux 6.18');
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'', KernelFromLabel(''), '');
  CheckEq(#$CC#$C9#$DB#$C5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3'', KernelFromLabel('GNU with '), '');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
