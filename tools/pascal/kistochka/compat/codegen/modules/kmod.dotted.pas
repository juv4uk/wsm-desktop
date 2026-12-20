{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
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
