{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільні типи шару vy_os.

  Окремий юніт тому, що інакше виникає цикл: vy_os уживає
  vy_os_host, а vy_os_host мав би вживати vy_os заради TOsResult.
  FPC такої петлі не приймає. Тип живе тут, і петлі немає.
}

unit vy_os_types;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

type
  { Коди, а не винятки: у ядрі винятків немає. Функція повертає код,
    і саме він є частиною контракту. }
  TOsResult = (osOk, osNotFound, osNotSupported, osFailed);

implementation

end.
