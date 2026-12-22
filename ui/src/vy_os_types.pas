{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільні типи шару vy_os.

  Окремий юніт тому, що інакше виникає цикл: vy_os уживає
  vy_os_host, а vy_os_host мав би вживати vy_os заради TOsResult.
  FPC такої петлі не приймає. Тип живе тут, і петлі немає.
}

unit vy_os_types;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

type
  { Коди, а не винятки: у ядрі винятків немає. Функція повертає код,
    і саме він є частиною контракту. }
  TOsResult = (osOk, osNotFound, osNotSupported, osFailed);

  { Запис пошуку в теці. Handle - непрозорий для того, хто кличе:
    хостова реалізація кладе туди індекс свого стану, ядрова - нуль.
    Споживач бачить лише Name і ніколи не заглядає всередину. }
const
  { Значення збігається з faDirectory у FPC: його не можна вживати в
    ядрі, бо воно з SysUtils, але біт той самий, і ABI тут не наш. }
  OS_FA_DIRECTORY = $00000010;

  { Те саме, що faAnyFile: усі біти, тобто без фільтра. Передати 0
    означає "лише звичайні", і тоді зникають приховані записи - саме
    на цьому впав тест справжньої ФС. }
  OS_FA_ANY = $0000003F;

  { Роздільник шляху. У SysUtils це PathDelim, і на Linux він '/'.
    Назвав своїм ім'ям, бо брати SysUtils заради одного символу
    безглуздо, а мовчазний '/' по всьому коду - гірше за іменовану
    константу. }
  OS_PATH_DELIM = '/';

type
  { Джерело часу. Ядро не має ні Now, ні DecodeTime - воно читає RTC і
    підставляє сюди свій читач. Хост лишає nil і бере системний час. }
  TOsClockHook = function(out Y, Mo, D, H, Mi, S: LongInt): Boolean;

  { Рядок номер Index (з нуля) про сховище для вікна "Система". Хост лишає nil; ядро підставляє те, що
    справді довело (K6). False означає "нічого сказати": вікно рядка не показує. }
  TOsStorageHook = function(Index: LongInt; out Line: string): Boolean;

  { Один сектор диска (512 байтів). }
  TOsSector = array[0..511] of Byte;

  { Диск номер Index (з нуля) для вікна "Диски": назва й кількість доступних секторів. False означає
    "такого диска нема". Хост лишає nil; ядро підставляє лише диски, які довела проба K6 у VM. }
  TOsDiskInfoHook = function(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
  { Читання одного сектора. Лише читання: запису в цьому шарі нема. Повертає OsDiskOk або код помилки. }
  TOsDiskReadHook = function(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;

  { Виконати системну дію: вимкнути (Reboot = False) або перезавантажити
    (Reboot = True). True означає "команду видано", а не "машина вже
    вимкнулась": фізичну дію доводить приймання в QEMU, а не цей хук.
    Хост лишає nil - вимкнути чужий Linux з-під Вишні нічим, і вдавати
    це не слід. }
  TOsPowerHook = function(Reboot: Boolean): Boolean;

type
  TOsSearchRec = record
    Name: string;
    Size: Int64;
    Attr: LongInt;
    Handle: PtrInt;
  end;

implementation

end.
