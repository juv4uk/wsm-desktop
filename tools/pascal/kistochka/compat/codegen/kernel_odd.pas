{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_odd;

{ Odd(X): молодший біт цілого, true якщо непарне. FPC бере знакові й
  беззнакові цілі (Byte..QWord, ShortInt..Int64), а Char/Boolean/покажчик
  не бере. Стіна: ui/src/vy_fat.pas:310, `if Odd(C) then` з C: LongWord -
  Кісточка відмовляла ceUnknownName (Odd не була відома як вбудована).
  Тут і LongWord-гілка з vy_fat (shr 4 / and $FFF), і знакові від'ємні
  (Odd(-7) = true, Odd(-8) = false), і стала. }

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

var
  B: Byte;
  W: Word;
  L: LongWord;
  Q: QWord;
  S: ShortInt;
  M: SmallInt;
  I: LongInt;
  N: Int64;
  Raw, C: LongWord;
  Flag: Boolean;

begin
  B := 3; W := 4; L := 5; Q := 6;
  S := -7; M := -8; I := 9; N := -10;

  if not Odd(B) then Halt(1);
  if Odd(W) then Halt(2);
  if not Odd(L) then Halt(3);
  if Odd(Q) then Halt(4);
  if not Odd(S) then Halt(5);
  if Odd(M) then Halt(6);
  if not Odd(I) then Halt(7);
  if Odd(N) then Halt(8);

  if not Odd(255) then Halt(9);
  if Odd(256) then Halt(10);

  { Той самий вираз, що в ui/src/vy_fat.pas:310. }
  C := 3;
  Raw := 0;
  if Odd(C) then
    Raw := Raw shr 4
  else
    Raw := Raw and $FFF;
  if Raw <> 0 then
    Halt(11);
  C := 2;
  Raw := $FFFF;
  if Odd(C) then
    Raw := Raw shr 4
  else
    Raw := Raw and $FFF;
  if Raw <> $FFF then
    Halt(12);

  Flag := Odd(L);
  if not Flag then Halt(13);
  if (not Odd(W)) and Odd(L) and (Odd(S) or Odd(Q)) then
    WriteLn('ok')
  else
    Halt(14);
end.
