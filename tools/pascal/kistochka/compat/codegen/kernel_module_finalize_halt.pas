{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Halt(3) теж виконує finalization, як FPC: код Halt лягає в ExitCode, потім
  секції final у зворотному порядку. Тут B: 3*2=6, A: 6+100=106. }
program kernel_module_finalize_halt;

{$mode fpc}{$CODEPAGE UTF8}{$H-}

uses kmod_init_b;

begin
  TouchB;
  WriteLn('before halt');
  Halt(3);
end.
