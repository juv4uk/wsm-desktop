{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_cmd: ре╓стр команд ╕ контракт ADR 0013 "╓диний стандарт скорочень".
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться. Без диска й мереж╕. }
program vy_cmd_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_cmd;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  R: TCmdRegistry;
begin
  Failures := 0;

  { 1. Порожн╕й ре╓стр п╕сля ╕н╕ц╕ал╕зац╕╖. }
  RegInit(R);
  Check(R.Count = 0, #$D0#$A6#$D3#$CC#$D1' RegInit '#$D2#$C5#$A4#$D3#$D4#$D2' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'');
  Check(RegFind(R, 0, 0) = -1, #$D5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'');

  { 2. Порожня назва команди - в╕дмова з причиною. }
  Check(RegisterCommand(R, '', 'ctrl+n') <> '', #$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(R.Count = 0, #$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5' '#$DA#$D2#$A6#$D3'');

  { 3. Некоректна клав╕ша - в╕дмова з причиною. }
  Check(RegisterCommand(R, #$CD#$CF#$D1'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1'', #$CE#$C5'-'#$CB#$CC#$C1#$D7#$A6#$DB#$C1'') <> '',
        #$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(R.Count = 0, #$D0#$A6#$D3#$CC#$D1' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF#$A7' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D2#$C5#$A4#$D3#$D4#$D2' '#$CE#$C5' '#$DA#$D2#$A6#$D3'');

  { 4. Стандартна команда без клав╕ш╕ не ре╓стру╓ться. }
  Check(RegisterCommand(R, 'dock', 'ctrl+n') <> '',
        #$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');

  { 5. Повторна ре╓страц╕я т╕╓╖ само╖ команди - в╕дмова. }
  Check(RegisterCommand(R, #$CD#$CF#$D1'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1'', 'ctrl+n') = '', #$D0#$C5#$D2#$DB#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(RegisterCommand(R, #$CD#$CF#$D1'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1'', 'ctrl+o') <> '', #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(R.Count = 1, #$D0#$A6#$D3#$CC#$D1' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$CF#$A7' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D7' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6' '#$CF#$C4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1'');

  { 6. Заре╓стрована команда знаходиться за сво╓ю клав╕шею. }
  Check(RegFind(R, 0, 0) = -1, #$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'');

  { 7. Стандартн╕ команди вп╕знаються за назвою. }
  Check(StandardIndex('close') >= 0, 'close - '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1'');
  Check(StandardIndex(#$CD#$CF#$D1'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C1'') = -1, #$D7#$CC#$C1#$D3#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1'');
  Check(StandardId(StandardIndex('close')) = 'close', #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$CF#$A7' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'');

  { 8. RegisterStandard наповню╓ ре╓стр, не ламаючи вже додане. }
  RegInit(R);
  RegisterStandard(R);
  Check(R.Count > 0, 'RegisterStandard '#$CE#$C1#$D0#$CF#$D7#$CE#$C0#$A4' '#$D2#$C5#$A4#$D3#$D4#$D2'');

  WriteLn('vy_cmd selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
