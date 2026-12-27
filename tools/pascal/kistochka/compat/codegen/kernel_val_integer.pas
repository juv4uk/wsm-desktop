{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Val(S, V, Code)` для цілих: розбір числа з рядка. FPC 3.3.1: пропускає
  провідні пробіли, знак +/-, префікс $ або 0x для шістнадцяткових. Вихід за
  межі цілі - Code := позиція цифри, що переповнила (з 1), і V := 0;
  шістнадцяткове загортається в розрядність цілі ($FFFFFFFF у LongInt дає -1),
  а за розрядність - така сама відмова з позицією. Беззнаковій цілі '-' не
  можна: Code := позиція знака. На першому нецифровому символі Code := його
  позиція (з 1) і V := 0; інакше Code := 0.

  Стіна: ui/src/vy_events.pas:277 `Val(Copy(N, 2, Length(N)), F, Code)` -
  System-процедура Val давала ceUnknownName.

  Що перевіряється: звичайне число, хвіст-сміття, порожній рядок, знак,
  `$FF`, `0x10`, провідні пробіли, хвіст-пробіл, переповнення, межі LongInt,
  провідні нулі; усе порівнюється з FPC побайтно. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_val_integer;

var
  V: LongInt;
  C: LongInt;
  B: Byte;

begin
  V := -1; Val('123', V, C); WriteLn(V, ' ', C);
  V := -1; Val('12x', V, C); WriteLn(V, ' ', C);
  V := -1; Val('', V, C); WriteLn(V, ' ', C);
  V := -1; Val('-5', V, C); WriteLn(V, ' ', C);
  V := -1; Val('+7', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$FF', V, C); WriteLn(V, ' ', C);
  V := -1; Val('0x10', V, C); WriteLn(V, ' ', C);
  V := -1; Val(' 12', V, C); WriteLn(V, ' ', C);
  V := -1; Val('12 ', V, C); WriteLn(V, ' ', C);
  V := -1; Val('99999999999', V, C); WriteLn(V, ' ', C);
  V := -1; Val('2147483647', V, C); WriteLn(V, ' ', C);
  V := -1; Val('2147483648', V, C); WriteLn(V, ' ', C);
  V := -1; Val('-2147483648', V, C); WriteLn(V, ' ', C);
  V := -1; Val('00012', V, C); WriteLn(V, ' ', C);
  V := -1; Val('12.5', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$FFFFFFFF', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$100000000', V, C); WriteLn(V, ' ', C);
  V := -1; Val('-2147483649', V, C); WriteLn(V, ' ', C);
  V := -1; Val('2147483648x', V, C); WriteLn(V, ' ', C);
  V := -1; Val(' 2147483648', V, C); WriteLn(V, ' ', C);
  B := 7; Val('256', B, C); WriteLn(B, ' ', C);
  B := 7; Val('-1', B, C); WriteLn(B, ' ', C);
  B := 7; Val('$FF', B, C); WriteLn(B, ' ', C);
  B := 7; Val('$100', B, C); WriteLn(B, ' ', C);
end.
