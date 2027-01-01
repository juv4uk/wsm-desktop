{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Ініціалізатор глобальної змінної обмеженого рядка: `S: string[N] = '...'`.

  Стіна: ui/src/vy_disk_view.pas:75 `Input: string[DiskViewInputMax] = ''`.
  Оголошення з ініціалізатором відхилялося ceUnsupported, бо перевірка
  забороняла ініціалізатор для всього, що має Kind dkArray, а ShortString -
  це dkArray зі ShortStr = True. Тепер блок 256 байтів заповнює стартовий
  thunk тим самим присвоєнням ShortString, що й `S := '...'`: блок-джерело
  з пулу, копія з обрізанням до місткості типу.

  Що перевіряється:

  - порожній ініціалізатор (`= ''`) і непорожній літерал;
  - літерал довший за місткість - обрізається, як у FPC;
  - односимвольний літерал;
  - ініціалізована змінна потім звичайно перезаписується.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
program kernel_shortstring_global_init;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

const
  NameMax = 16;

var
  Empty: string[NameMax] = '';
  Txt: string[NameMax] = 'kistochka';
  Cut: string[4] = 'kistochka';
  One: string[8] = 'x';
  Later: string[NameMax];

begin
  if Length(Empty) <> 0 then Halt(1);
  if Length(Txt) <> 9 then Halt(2);
  if Txt <> 'kistochka' then Halt(3);
  if Length(Cut) <> 4 then Halt(4);
  if Cut <> 'kist' then Halt(5);
  if Length(One) <> 1 then Halt(6);
  if One <> 'x' then Halt(7);

  Later := Txt + '!';
  if Length(Later) <> 10 then Halt(8);

  WriteLn('[', Empty, '] ', Length(Empty));
  WriteLn('[', Txt, '] ', Length(Txt));
  WriteLn('[', Cut, '] ', Length(Cut));
  WriteLn('[', One, '] ', Length(One));
  WriteLn('[', Later, '] ', Length(Later));

  Txt := 'zz';
  if (Txt <> 'zz') or (Length(Txt) <> 2) then Halt(9);
  if Length(Cut) <> 4 then Halt(10);
  WriteLn('[', Txt, '] ', Length(Txt));
  Halt(11);
end.
