{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Глобальна змінна Sector в іншому модулі: вкладена рутина з тим самим
  іменем у програмі мусить її затіняти (фікстура
  kernel_nested_shadows_unit_global). }
unit kmod_sector_global;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

var
  Sector: LongInt;

implementation

end.
