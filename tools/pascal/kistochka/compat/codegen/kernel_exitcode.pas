{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ExitCode - системна змінна FPC (LongInt): код виходу процесу. Читання
  дає записане значення, а нормальне завершення програми повертає його як
  код виходу. FPC приймає програму й виходить із кодом 7. }
program kernel_exitcode;

{$mode fpc}{$CODEPAGE UTF8}

begin
  WriteLn('before=', ExitCode);
  ExitCode := 7;
  WriteLn('after=', ExitCode);
end.
