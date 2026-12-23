{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Глобальний масив, більший за 4 МБ (тут 8 МБ). Саме на цьому спинявся
  самозбір: пул арен драйвера - array[0..50331647] of Byte, і Кісточка
  відмовляла ceTooLarge ще на оголошенні типу, бо MaxAggregate = 4 МБ
  застосовувався до всіх агрегатів без огляду на те, де вони лежать.
  Глобальні змінні тепер живуть у .bss образу (сторінки віддає ядро
  нулями), тому межа статичного масиву - MaxStaticAggregate (спершу
  64 МБ, тепер 256 МБ - див. kernel_static_aggregate_above_64m),
  а рамка стека лишається на MaxFrame. FPC кладе це в .bss так само. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_huge_global;
const
  Count = 2097152;                  { 2 097 152 x 4 = 8 МБ }
type
  TBig = array[0..Count - 1] of LongInt;
var
  G: TBig;
  I, Sum: LongInt;
begin
  { Сторінки .bss мусять бути нульовими: сума недоторканого масиву - 0. }
  Sum := 0;
  for I := 0 to Count - 1 do
    Sum := Sum + G[I];
  if Sum <> 0 then
    Halt(1);
  G[0] := 11;
  G[Count div 2] := 22;
  G[Count - 1] := 33;
  if G[0] + G[Count div 2] + G[Count - 1] <> 66 then
    Halt(2);
  if G[1] <> 0 then
    Halt(3);
end.
