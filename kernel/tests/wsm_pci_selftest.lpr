{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.pci: адреса конф╕гурац╕йного простору PCI.
  Чиста арифметика, без порт╕в. }
program wsm_pci_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.pci;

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

begin
  Failures := 0;

  { 1. Нульова адреса: лише б╕т ув╕мкнення. }
  Check(WsmPciAddress(0, 0, 0, 0) = $80000000, #$DB#$C9#$CE#$C1' 0, '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' 0, '#$C6#$D5#$CE#$CB#$C3#$A6#$D1' 0, '#$DA#$D3#$D5#$D7' 0');

  { 2. Зсув вир╕вню╓ться до 4 байт╕в: молодш╕ два б╕ти в╕дкидаються. }
  Check(WsmPciAddress(0, 0, 0, 3) = $80000000, #$DA#$D3#$D5#$D7' 3 '#$D7#$C9#$D2#$A6#$D7#$CE#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' 0');
  Check(WsmPciAddress(0, 0, 0, 4) = $80000004, #$DA#$D3#$D5#$D7' 4 '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1);
  Check(WsmPciAddress(0, 0, 0, $FF) = $800000FC, #$DA#$D3#$D5#$D7' $FF '#$D7#$C9#$D2#$A6#$D7#$CE#$C0#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' $FC');

  { 3. Кожне поле на сво╓му м╕сц╕. }
  Check(WsmPciAddress(1, 0, 0, 0) = $80010000, #$DB#$C9#$CE#$C1' 1 '#$2D#$3E' '#$C2#$A6#$D4#$C9' 16-23');
  Check(WsmPciAddress(0, 1, 0, 0) = $80000800, #$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' 1 '#$2D#$3E' '#$C2#$A6#$D4#$C9' 11-15');
  Check(WsmPciAddress(0, 0, 1, 0) = $80000100, #$C6#$D5#$CE#$CB#$C3#$A6#$D1' 1 '#$2D#$3E' '#$C2#$A6#$D4#$C9' 8-10');

  { 4. Поля маскуються: зайв╕ б╕ти не прот╕кають у сус╕дн╕. }
  Check(WsmPciAddress($100, 0, 0, 0) = $80000000, #$DB#$C9#$CE#$C1' '#$D0#$CF#$CE#$C1#$C4' $FF '#$CD#$C1#$D3#$CB#$D5#$A4#$D4#$D8#$D3#$D1);
  Check(WsmPciAddress(0, $20, 0, 0) = $80000000, #$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$D0#$CF#$CE#$C1#$C4' $1F '#$CD#$C1#$D3#$CB#$D5#$A4#$D4#$D8#$D3#$D1);
  Check(WsmPciAddress(0, 0, 8, 0) = $80000000, #$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$D0#$CF#$CE#$C1#$C4' 7 '#$CD#$C1#$D3#$CB#$D5#$A4#$D4#$D8#$D3#$D1);

  { 5. Типова адреса в╕деокарти: шина 0, пристр╕й 2, функц╕я 0. }
  Check(WsmPciAddress(0, 2, 0, 0) = $80001000, #$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' 2 '#$2D#$3E' $1000');

  WriteLn('wsm.pci selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
