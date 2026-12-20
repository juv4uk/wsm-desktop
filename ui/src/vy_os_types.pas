{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сп╕льн╕ типи шару vy_os.

  Окремий юн╕т тому, що ╕накше виника╓ цикл: vy_os ужива╓
  vy_os_host, а vy_os_host мав би вживати vy_os заради TOsResult.
  FPC тако╖ петл╕ не прийма╓. Тип живе тут, ╕ петл╕ нема╓.
}

unit vy_os_types;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  { Коди, а не винятки: у ядр╕ винятк╕в нема╓. Функц╕я поверта╓ код,
    ╕ саме в╕н ╓ частиною контракту. }
  TOsResult = (osOk, osNotFound, osNotSupported, osFailed);

  { Запис пошуку в тец╕. Handle - непрозорий для того, хто кличе:
    хостова реал╕зац╕я кладе туди ╕ндекс свого стану, ядрова - нуль.
    Споживач бачить лише Name ╕ н╕коли не загляда╓ всередину. }
const
  { Значення зб╕га╓ться з faDirectory у FPC: його не можна вживати в
    ядр╕, бо воно з SysUtils, але б╕т той самий, ╕ ABI тут не наш. }
  OS_FA_DIRECTORY = $00000010;

  { Те саме, що faAnyFile: ус╕ б╕ти, тобто без ф╕льтра. Передати 0
    означа╓ "лише звичайн╕", ╕ тод╕ зникають прихован╕ записи - саме
    на цьому впав тест справжньо╖ ФС. }
  OS_FA_ANY = $0000003F;

  { Розд╕льник шляху. У SysUtils це PathDelim, ╕ на Linux в╕н '/'.
    Назвав сво╖м ╕м'ям, бо брати SysUtils заради одного символу
    безглуздо, а мовчазний '/' по всьому коду - г╕рше за ╕меновану
    константу. }
  OS_PATH_DELIM = '/';

type
  { Джерело часу. Ядро не ма╓ н╕ Now, н╕ DecodeTime - воно чита╓ RTC ╕
    п╕дставля╓ сюди св╕й читач. Хост лиша╓ nil ╕ бере системний час. }
  TOsClockHook = function(out Y, Mo, D, H, Mi, S: LongInt): Boolean;

  { Рядок номер Index (з нуля) про сховище для в╕кна "Система". Хост лиша╓ nil; ядро п╕дставля╓ те, що
    справд╕ довело (K6). False означа╓ "н╕чого сказати": в╕кно рядка не показу╓. }
  TOsStorageHook = function(Index: LongInt; out Line: string): Boolean;

  { Один сектор диска (512 байт╕в). }
  TOsSector = array[0..511] of Byte;

  { Диск номер Index (з нуля) для в╕кна "Диски": назва й к╕льк╕сть доступних сектор╕в. False означа╓
    "такого диска нема". Хост лиша╓ nil; ядро п╕дставля╓ лише диски, як╕ довела проба K6 у VM. }
  TOsDiskInfoHook = function(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
  { Читання одного сектора. Лише читання: запису в цьому шар╕ нема. Поверта╓ OsDiskOk або код помилки. }
  TOsDiskReadHook = function(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;

type
  TOsSearchRec = record
    Name: string;
    Size: Int64;
    Attr: LongInt;
    Handle: PtrInt;
  end;

implementation

end.
