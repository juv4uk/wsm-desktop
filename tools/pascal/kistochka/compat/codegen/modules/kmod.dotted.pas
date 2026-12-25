{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{ Модуль зі складеним іменем - так звуться всі модулі ядра (wsm.memmap,
  wsm.serial) і самі модулі Кісточки. Крапка в імені не робить модуль
  іншим: ім'я в uses мусить збігатися з іменем у заголовку unit. }
unit kmod.dotted;

interface

function DottedValue: LongInt;

implementation

function DottedValue: LongInt;
begin
  DottedValue := 40;
end;

end.
