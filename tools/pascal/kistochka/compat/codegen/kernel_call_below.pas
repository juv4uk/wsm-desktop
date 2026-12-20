{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик підпрограми, чий заголовок у interface, а тіло - нижче в тому
  самому unit. Прохід заголовків реєструє його до генерації тіл.
  5 + 7 + 2*4 = 20, інакше Halt(1). }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_call_below;

uses kmod_call_below;

var
  Total: LongInt;

begin
  Total := 0;
  First(Total);
  if Total <> 20 then Halt(1);
  Halt(40);
end.
