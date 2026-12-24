{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Зовнішня процедура без тіла: wsm.runtime.pas оголошує так
  FPC_INITIALIZEUNITS. У Кісточки немає секцій initialization, тож хук
  стає порожньою процедурою (ret) і виклик не валить генерацію. }
program kernel_external_initunits;

{$mode fpc}{$CODEPAGE UTF8}

procedure InitUnits; external name 'FPC_INITIALIZEUNITS';

begin
  InitUnits;
  WriteLn('ok');
end.
