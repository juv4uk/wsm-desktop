{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклики походять з окремого unit: саме його object file має експортувати alias. }
program kernel_public_name;

{$mode fpc}{$CODEPAGE UTF8}{$ASMMODE INTEL}

uses kmod_public_name;

begin
  ExportedRoutine(1);
end.
