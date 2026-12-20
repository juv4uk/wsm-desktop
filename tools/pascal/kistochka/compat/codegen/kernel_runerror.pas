{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ RunError(N) - вбудована процедура RTL, яка завершу╓ програму кодом N.
  У п╕дмножин╕ вона означа╓ те саме, що Halt(N) для коду виходу, ╕ саме так
  ╖╖ вжива╓ ядро (wsm.kheap: RunError(203) при нестач╕ пам'ят╕).
  Ф╕кстура зв╕ря╓ код виходу з FPC: 203. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}{$H-}
program kernel_runerror;

begin
  RunError(203);
  Halt(0);
end.
