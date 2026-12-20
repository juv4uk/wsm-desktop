{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Модуль з╕ складеним ╕менем - так звуться вс╕ модул╕ ядра (wsm.memmap,
  wsm.serial) ╕ сам╕ модул╕ К╕сточки. Крапка в ╕мен╕ не робить модуль
  ╕ншим: ╕м'я в uses мусить зб╕гатися з ╕менем у заголовку unit. }
unit kmod.dotted;

interface

function DottedValue: LongInt;

implementation

function DottedValue: LongInt;
begin
  DottedValue := 40;
end;

end.
