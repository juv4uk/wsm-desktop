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

  { Запис пошуку в теці. Handle — непрозорий для того, хто кличе:
    хостова реалізація кладе туди індекс свого стану, ядрова — нуль.
    Споживач бачить лише Name і ніколи не заглядає всередину. }
const
  { Значення збігається з faDirectory у FPC: його не можна вживати в
    ядрі, бо воно з SysUtils, але біт той самий, і ABI тут не наш. }
  OS_FA_DIRECTORY = $00000010;

type
  TOsSearchRec = record
    Name: string;
    Size: Int64;
    Attr: LongInt;
    Handle: PtrInt;
  end;

implementation

end.
