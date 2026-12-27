{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_abs;

{ Abs(X): модуль цілого. FPC бере знакові й беззнакові цілі (Byte..QWord,
  ShortInt..Int64), а Char/Boolean/покажчик не бере. Стіна:
  ui/src/vy_events.pas:357, `(Abs(X - T.X) <= DblSlop)` з X, T.X: LongInt -
  Кісточка відмовляла ceUnknownName (Abs не була відома як вбудована), і
  через це не кодогенерувалося п'ять модулів ядра. Тут і той самий вираз,
  і знакові від'ємні, і беззнакові, і стала. }

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

const
  DblSlop = 4;

type
  TClickTracker = record
    Have: Boolean;
    X, Y: LongInt;
    TimeMs: Int64;
  end;

function ClickIsDouble(const T: TClickTracker; X, Y: LongInt): Boolean;
begin
  ClickIsDouble := (Abs(X - T.X) <= DblSlop) and (Abs(Y - T.Y) <= DblSlop);
end;

var
  B: Byte;
  W: Word;
  L: LongWord;
  Q: QWord;
  S: ShortInt;
  M: SmallInt;
  I: LongInt;
  N: Int64;
  T: TClickTracker;

begin
  B := 7; W := 8; L := 9; Q := 10;
  S := -11; M := -12; I := -13; N := -14;

  if Abs(B) <> 7 then Halt(1);
  if Abs(W) <> 8 then Halt(2);
  if Abs(L) <> 9 then Halt(3);
  { Abs(QWord) у FPC неоднозначний (QWord -> Int64 або Extended), тож
    беззнакове 64-бітне - через Int64. }
  if Abs(Int64(Q)) <> 10 then Halt(4);
  if Abs(S) <> 11 then Halt(5);
  if Abs(M) <> 12 then Halt(6);
  if Abs(I) <> 13 then Halt(7);
  if Abs(N) <> 14 then Halt(8);

  { Додатні значення лишаються собою. }
  I := 21; N := 22;
  if Abs(I) <> 21 then Halt(9);
  if Abs(N) <> 22 then Halt(10);

  { Сталі й вирази. }
  if Abs(-31) <> 31 then Halt(11);
  if Abs(32) <> 32 then Halt(12);
  if Abs(3 - 40) <> 37 then Halt(13);

  { Найменше значення типу: модуль не вміщається, але біти ті самі, що й у
    FPC - дзеркало двійкового доповнення. }
  I := Low(LongInt);
  if Abs(I) <> Low(LongInt) then Halt(14);
  N := Low(Int64);
  if Abs(N) <> Low(Int64) then Halt(15);

  { Той самий вираз, що в ui/src/vy_events.pas:357. }
  T.Have := True; T.X := 100; T.Y := 200; T.TimeMs := 0;
  if not ClickIsDouble(T, 103, 197) then Halt(16);
  if ClickIsDouble(T, 105, 200) then Halt(17);
  if ClickIsDouble(T, 100, 195) then Halt(18);

  I := -13; N := -14;
  if (Abs(I) > 0) and (Abs(N) > 0) and (Abs(-5) = 5) then
    WriteLn('ok')
  else
    Halt(19);
end.
