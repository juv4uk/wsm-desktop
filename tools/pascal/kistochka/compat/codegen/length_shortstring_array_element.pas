{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Length(M[K])` просто на елементі масиву рядків.

  Стіна самозбірки: після сталої-масиву `ShortString` (попередній крок) у
  `kistochka_kernel_report.pas` лишалося `Length(DepSources[Count])`, а в
  `kistochka.lpr` - масиви `array[0..N] of ShortString`. Доти Кісточка
  приймала в `Length` лише просте ім'я змінної: аргумент-індекс відмовляв
  `ceUnsupported`, хоч FPC рахує довжину елемента так само, як змінної -
  байт `[0]` елемента.

  Що перевіряється:

  - довжина елемента змінного масиву `array[0..N] of ShortString`;
  - те саме для сталої-масиву (`const M: array[0..N] of ShortString`);
  - елемент з довжиною 0 і елемент, записаний у рантаймі;
  - довжина самого масиву `Length(A)` лишається відмовою: масив - не рядок,
    і Кісточка не вигадує для нього числа.

  Літерали тут ASCII: кирилиця в ShortString залежить від кодової сторінки
  джерела, а цей крок - про `Length`, не про кодування (його перевіряють
  окремі koi8u-фікстури).

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program length_shortstring_array_element;

const
  Masks: array[0..2] of ShortString = ('*.pas', '', '*.lpr');

var
  Names: array[0..2] of ShortString;
  I, Total: LongInt;

begin
  Names[0] := 'kistochka';
  Names[1] := '';
  Names[2] := 'kernel';
  Total := 0;
  for I := 0 to 2 do
  begin
    WriteLn('[', Names[I], ']', Length(Names[I]));
    Total := Total + Length(Names[I]);
  end;
  for I := 0 to 2 do
  begin
    WriteLn('[', Masks[I], ']', Length(Masks[I]));
    Total := Total + Length(Masks[I]);
  end;
  WriteLn('total=', Total);
  Halt(Total mod 256);
end.
