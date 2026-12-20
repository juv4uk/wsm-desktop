{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.pci: адреса конф╕гурац╕йного простору PCI.
  Чиста арифметика, без порт╕в. }
program wsm_pci_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check(WsmPciAddress(0, 0, 0, 0) = $80000000, 'шина 0, пристр╕й 0, функц╕я 0, зсув 0');

  { 2. Зсув вир╕вню╓ться до 4 байт╕в: молодш╕ два б╕ти в╕дкидаються. }
  Check(WsmPciAddress(0, 0, 0, 3) = $80000000, 'зсув 3 вир╕вню╓ться до 0');
  Check(WsmPciAddress(0, 0, 0, 4) = $80000004, 'зсув 4 збер╕га╓ться');
  Check(WsmPciAddress(0, 0, 0, $FF) = $800000FC, 'зсув $FF вир╕вню╓ться до $FC');

  { 3. Кожне поле на сво╓му м╕сц╕. }
  Check(WsmPciAddress(1, 0, 0, 0) = $80010000, 'шина 1 -> б╕ти 16-23');
  Check(WsmPciAddress(0, 1, 0, 0) = $80000800, 'пристр╕й 1 -> б╕ти 11-15');
  Check(WsmPciAddress(0, 0, 1, 0) = $80000100, 'функц╕я 1 -> б╕ти 8-10');

  { 4. Поля маскуються: зайв╕ б╕ти не прот╕кають у сус╕дн╕. }
  Check(WsmPciAddress($100, 0, 0, 0) = $80000000, 'шина понад $FF маску╓ться');
  Check(WsmPciAddress(0, $20, 0, 0) = $80000000, 'пристр╕й понад $1F маску╓ться');
  Check(WsmPciAddress(0, 0, 8, 0) = $80000000, 'функц╕я понад 7 маску╓ться');

  { 5. Типова адреса в╕деокарти: шина 0, пристр╕й 2, функц╕я 0. }
  Check(WsmPciAddress(0, 2, 0, 0) = $80001000, 'пристр╕й 2 -> $1000');

  WriteLn('wsm.pci selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
