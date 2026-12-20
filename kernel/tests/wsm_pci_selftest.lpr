{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.pci: адреса конфігураційного простору PCI.
  Чиста арифметика, без портів. }
program wsm_pci_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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

  { 1. Нульова адреса: лише біт увімкнення. }
  Check(WsmPciAddress(0, 0, 0, 0) = $80000000, 'шина 0, пристрій 0, функція 0, зсув 0');

  { 2. Зсув вирівнюється до 4 байтів: молодші два біти відкидаються. }
  Check(WsmPciAddress(0, 0, 0, 3) = $80000000, 'зсув 3 вирівнюється до 0');
  Check(WsmPciAddress(0, 0, 0, 4) = $80000004, 'зсув 4 зберігається');
  Check(WsmPciAddress(0, 0, 0, $FF) = $800000FC, 'зсув $FF вирівнюється до $FC');

  { 3. Кожне поле на своєму місці. }
  Check(WsmPciAddress(1, 0, 0, 0) = $80010000, 'шина 1 -> біти 16-23');
  Check(WsmPciAddress(0, 1, 0, 0) = $80000800, 'пристрій 1 -> біти 11-15');
  Check(WsmPciAddress(0, 0, 1, 0) = $80000100, 'функція 1 -> біти 8-10');

  { 4. Поля маскуються: зайві біти не протікають у сусідні. }
  Check(WsmPciAddress($100, 0, 0, 0) = $80000000, 'шина понад $FF маскується');
  Check(WsmPciAddress(0, $20, 0, 0) = $80000000, 'пристрій понад $1F маскується');
  Check(WsmPciAddress(0, 0, 8, 0) = $80000000, 'функція понад 7 маскується');

  { 5. Типова адреса відеокарти: шина 0, пристрій 2, функція 0. }
  Check(WsmPciAddress(0, 2, 0, 0) = $80001000, 'пристрій 2 -> $1000');

  WriteLn('wsm.pci selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
