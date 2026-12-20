{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перемикачі компіляції {$X+} / {$X-}: керування перевірками часу
  виконання FPC (діапазон, переповнення, коротке замикання, розмір).
  Кісточка генерує код прямо й таких перевірок не має, тож перемикач
  на вихід не впливає - але лексер мусить його прийняти.
  Саме через {$Q-}{$R-} не розбирався kernel/wsm_block.pas, а від
  нього залежали чотири модулі ядра. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$B-}{$S-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_switch_directives;

var
  N: LongInt;

begin
  N := 7;
  if N * 6 <> 42 then Halt(1);
end.
