{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Старший біт беззнакового 64-бітного значення: стала, зсув і друк.

  Стіна збірки ядра: `kernel/src/wsm.paging.pas` будує маски сторінок як
  `QWord(1) shl 63` і `QWord($000FFFFFFFFFF000)`. Кісточка відмовляла на
  першій (`ceTypeMismatch`), бо згортання сталих рахувало все в Int64 і
  тримало межу зсуву 62: для знакового `1 shl 63` це правильно (не влізає),
  для беззнакового - ні, там старший біт це звичайна цифра. Через це модуль
  не кодогенерувався.

  Друга половина тієї самої межі - друк: `WriteLn(QWord($FFFFFFFFFFFFFFFF))`
  давав `-1`, бо десятковий вивід завжди вважав число знаковим. FPC друкує
  `18446744073709551615`. Це вже не відмова, а тихо неправильний вивід - і
  саме такі числа потрапляють у діагностику ядра (адреси, маски, CR3).

  Що перевіряється:

  - `QWord(1) shl 63`, `QWord($8000000000000000) shr 63` і нетипізоване
    `1 shl 63` (FPC підвищує його до QWord) - та сама розкладка, що в FPC;
  - маска адреси сторінки `QWord($000FFFFFFFFFF000)` і комбінація зі старшим
    бітом (`or`), як у `wsm.paging.pas`;
  - друк QWord зі старшим бітом - беззнаковий, і друк LongWord не змінився;
  - зсуви праворуч над значенням зі старшим бітом - логічні, а не знакові;
  - змінна й стала дають те саме значення (стала не «згорнулась» в інше).

  Межа: знакове `-1 shl 63` лишається відмовою (у Int64 не влізає, і тихо
  підвищувати його до QWord не можна - це вже інший тип).

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_unsigned_top_bit;

const
  NoExec = QWord(1) shl 63;
  TopBit = QWord($8000000000000000);
  Promoted = 1 shl 63;
  AddressMask = QWord($000FFFFFFFFFF000);
  Mixed = QWord(1) shl 63 or QWord(4);
  AllBits = QWord($FFFFFFFFFFFFFFFF);

var
  Value: QWord;
  Small: LongWord;
  Shift: LongInt;

begin
  WriteLn(NoExec);
  WriteLn(TopBit);
  WriteLn(Promoted);
  WriteLn(AddressMask);
  WriteLn(Mixed);
  WriteLn(AllBits);

  { Зсув праворуч над старшим бітом - логічний. }
  WriteLn(TopBit shr 63);
  WriteLn(AllBits shr 32);
  Shift := 63;
  WriteLn(TopBit shr Shift);

  { Змінна й стала дають те саме значення. }
  Value := AllBits;
  WriteLn(Value);
  WriteLn(Value shr 32);
  if Value = AllBits then WriteLn('eq');

  { Друк беззнакових меншої ширини не змінився. }
  Small := LongWord($FFFFFFFF);
  WriteLn(Small);
  WriteLn(LongWord(0));

  { Маски: старший біт не робить значення «меншим за нуль». }
  if NoExec = TopBit then WriteLn('same');
  if (Mixed and NoExec) <> 0 then WriteLn('bit');
  if (Mixed and AddressMask) = 0 then WriteLn('mask');
  Halt(0);
end.
