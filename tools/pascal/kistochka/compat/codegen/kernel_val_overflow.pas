{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Val(S, V, Code)` для цілих: вихід за межі цілі. Еталон - FPC 3.3.1:
  переповнення десяткового числа дає Code := позиція цифри, що переповнила
  (з 1), і V := 0; шістнадцяткове загортається в розрядність цілі ($FFFFFFFF
  у LongInt дає -1), а за розрядність - така сама відмова з позицією;
  беззнаковій цілі '-' не можна: Code := позиція знака, V := 0.

  FPC 3.2.2 поводиться інакше (загортає й мовчить), тож фікстура має сенс
  лише з еталоном 3.3.1: codegen.sh пропускає її на 3.2.2 з причиною. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_val_overflow;

var
  V: LongInt;
  C: LongInt;
  B: Byte;

begin
  V := -1; Val('99999999999', V, C); WriteLn(V, ' ', C);
  V := -1; Val('2147483648', V, C); WriteLn(V, ' ', C);
  V := -1; Val('-2147483649', V, C); WriteLn(V, ' ', C);
  V := -1; Val('2147483648x', V, C); WriteLn(V, ' ', C);
  V := -1; Val(' 2147483648', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$FFFFFFFF', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$100000000', V, C); WriteLn(V, ' ', C);
  V := -1; Val('$80000000', V, C); WriteLn(V, ' ', C);
  B := 7; Val('256', B, C); WriteLn(B, ' ', C);
  B := 7; Val('-1', B, C); WriteLn(B, ' ', C);
  B := 7; Val('$FF', B, C); WriteLn(B, ' ', C);
  B := 7; Val('$100', B, C); WriteLn(B, ' ', C);
end.
