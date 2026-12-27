{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Корінь збірки ядра. Саме program, а не unit: лише для нього FPC складає таблицю
  initialization, яку викликає wsm.runtime. Головний блок не виконується, вхід це _start. }
program wsm_kernel;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  wsm.rtlboot,
  wsm.entry;

begin
end.
