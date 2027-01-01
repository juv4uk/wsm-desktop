{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Exit` у головній програмі завершує процес із кодом ExitCode, як FPC:
  програма друкує рядок і виходить із кодом 5. }
program kernel_exitcode_exit;

{$mode fpc}{$CODEPAGE UTF8}

begin
  ExitCode := 5;
  WriteLn('exit=', ExitCode);
  Exit;
  WriteLn('never');
end.
