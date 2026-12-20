{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вісімкові літерали: &755 - це 493. Ними kistochka.lpr ставить права
  на образ, і через них саморозбір упирався в рядок 527. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_octal;
const
  Mode = &755;
  Zero = &0;
  Max = &777;
  Step = &10;
begin
  if Mode <> 493 then
    Halt(1);
  if Zero <> 0 then
    Halt(2);
  if Max <> 511 then
    Halt(3);
  if Step <> 8 then
    Halt(4);
end.
