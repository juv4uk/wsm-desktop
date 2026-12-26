{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порядок секцій модулів, як у FPC: initialization - у порядку залежностей
  (A, тоді B), finalization - у зворотному (B, тоді A). Порядок видно з
  виводу init-секцій і з коду виходу: 12 після init, 124 після final. }
program kernel_module_init_order;

{$mode fpc}{$CODEPAGE UTF8}{$H-}

uses kmod_init_b;

begin
  TouchB;
  WriteLn('main ExitCode=', ExitCode);
end.
