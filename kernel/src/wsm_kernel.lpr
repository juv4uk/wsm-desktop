{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кор╕нь зб╕рки ядра. Саме program, а не unit: лише для нього FPC склада╓ таблицю
  initialization, яку виклика╓ wsm.runtime. Головний блок не викону╓ться, вх╕д це _start. }
program wsm_kernel;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  wsm.rtlboot,
  wsm.entry;

begin
end.
