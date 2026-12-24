{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Глобальна ShortString-змінна з ініціалізатором і Exit(літерал) із
  ShortString-функції.

  Стіни ui/src/vy_disk_view.pas:75 (`Input: string[DiskViewInputMax] = '';`)
  і :89 (`Exit('0')` у TDiskNum = string[31]): ініціалізатор глобальної
  ShortString-змінної відмовляв ceUnsupported (ShortString - теж dkArray, а
  ініціалізатор для масиву не приймався), а Exit з рядковим літералом у
  функції, що повертає ShortString, - ceTypeMismatch.

  Що перевіряється:

  - ініціалізатор: порожній, текст, обрізання до місткості, межа-стала;
  - Exit('0') і Exit('abc') з функції, що повертає string[N];
  - змінна після ініціалізатора звичайно перезаписується.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про ініціалізатор і Exit, не про
  кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_init_exit;

const
  CMax = 16;

type
  TDiskNum = string[31];

var
  Empty: string[CMax] = '';
  Text: string[8] = 'abc';
  Cut: string[3] = 'abcdef';
  Bounded: string[5] = 'xyz';

function Small(V: LongInt): TDiskNum;
begin
  if V = 0 then
    Exit('0');
  if V = 1 then
    Exit('abc');
  Result := 'zz';
end;

begin
  WriteLn('[', Empty, '] ', Length(Empty));
  WriteLn('[', Text, '] ', Length(Text));
  WriteLn('[', Cut, '] ', Length(Cut));
  WriteLn('[', Bounded, '] ', Length(Bounded));
  Text := 'zz';
  WriteLn('[', Text, '] ', Length(Text));
  WriteLn('small=', Small(0), ' ', Small(1), ' ', Small(2));
end.
