{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перемикач╕ комп╕ляц╕╖ {$X+} / {$X-}: керування перев╕рками часу
  виконання FPC (д╕апазон, переповнення, коротке замикання, розм╕р).
  К╕сточка генеру╓ код прямо й таких перев╕рок не ма╓, тож перемикач
  на вих╕д не вплива╓ - але лексер мусить його прийняти.
  Саме через {$Q-}{$R-} не розбирався kernel/wsm_block.pas, а в╕д
  нього залежали чотири модул╕ ядра. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$B-}{$S-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_switch_directives;

var
  N: LongInt;

begin
  N := 7;
  if N * 6 <> 42 then Halt(1);
end.
