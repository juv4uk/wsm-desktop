{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ RunError(N) - вбудована процедура RTL, яка завершує програму кодом N.
  У підмножині вона означає те саме, що Halt(N) для коду виходу, і саме так
  її вживає ядро (wsm.kheap: RunError(203) при нестачі пам'яті).
  Фікстура звіряє код виходу з FPC: 203. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_runerror;

begin
  RunError(203);
  Halt(0);
end.
