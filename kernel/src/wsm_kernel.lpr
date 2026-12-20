{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Корінь збірки ядра. Саме program, а не unit: лише для нього FPC складає таблицю
  initialization, яку викликає wsm.runtime. Головний блок не виконується, вхід це _start. }
program wsm_kernel;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  wsm.rtlboot,
  wsm.entry;

begin
end.
