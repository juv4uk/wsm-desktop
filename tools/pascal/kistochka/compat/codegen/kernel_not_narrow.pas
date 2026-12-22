{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Побітове `not` над вузьким цілим у підмножині.

  Стіна самозбірки ядра: `kernel/src/wsm.frames.pas:294` пише маску бітів
  стану кадру як `Byte(not Mask)` - `not` над `Byte`. Кісточка відмовляла
  `ceUnsupported` на будь-якому вузькому операнді (`Byte`, `Word`,
  `LongWord`, `ShortInt`, `SmallInt`), хоч FPC його приймає. Через це не
  кодогенерувався `wsm.frames.pas`, а за ним і `wsm.paging.pas`.

  Друга частина тієї ж межі - згортка сталих: `const C: Byte = 5` давало
  `not C` = -6, і присвоєння в `Byte` падало `ceNumberRange` на коректній
  програмі.

  Що перевіряється:

  - `not` лишається в типі операнда, як у FPC: `not Byte(5)` = 250,
    `not Word(0)` = 65535, `not LongWord(0)` = 4294967295;
  - знакові вузькі типи не втрачають знак: `not ShortInt(0)` = -1;
  - 32-бітне `not` не залишає одиниць у старшій половині регістра, тому
    `LongWord` друкується беззнаково (4294967295, а не -1);
  - те саме для типізованих сталих;
  - маска ширини працює в складеному виразі, як у `wsm.frames.pas`;
  - `not` над `Boolean` і над 64-бітним не змінені.

  Коди Halt - це і є доказ: той самий вихід під FPC і під Кісточкою. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_not_narrow;

const
  CByte: Byte = 5;
  CWord: Word = 0;
  CLong: LongWord = 0;
  CShort: ShortInt = 0;
  CSmall: SmallInt = 0;

var
  B: Byte;
  W: Word;
  L: LongWord;
  S: ShortInt;
  M: SmallInt;
  I: LongInt;
  Wide: LongInt;
  Flag: Boolean;

begin
  { Значення кожного вузького типу після not - у ширині того самого типу. }
  B := 5;
  W := 0;
  L := 0;
  S := 0;
  M := 0;
  I := 5;

  Wide := not B;
  if Wide <> 250 then Halt(1);
  Wide := not W;
  if Wide <> 65535 then Halt(2);
  Wide := not I;
  if Wide <> -6 then Halt(3);

  { Знакові вузькі: not ShortInt(0) - це -1, а не 255. }
  Wide := not S;
  if Wide <> -1 then Halt(4);
  Wide := not M;
  if Wide <> -1 then Halt(5);

  { Присвоєння назад у той самий тип не втрачає байтів. }
  B := not B;
  if B <> 250 then Halt(6);
  W := not W;
  if W <> 65535 then Halt(7);
  S := not S;
  if S <> -1 then Halt(8);

  { Типізовані сталі: та сама ширина, що в змінної. }
  B := not CByte;
  if B <> 250 then Halt(9);
  W := not CWord;
  if W <> 65535 then Halt(10);
  S := not CShort;
  if S <> -1 then Halt(11);
  M := not CSmall;
  if M <> -1 then Halt(12);
  L := not CLong;
  if L <> 4294967295 then Halt(13);

  { Складений вираз із маскою - саме те, що робить wsm.frames.pas:
    Mask := Byte(3 shl Shift); Byte(Bits and Byte(not Mask)) or ... }
  B := 48;
  if Byte(not B) <> 207 then Halt(14);
  B := Byte(3 shl 4);
  if B <> 48 then Halt(15);
  B := Byte(255 and Byte(not Byte(3 shl 4)));
  if B <> 207 then Halt(16);

  { Boolean і 64-бітне not лишилися як були. }
  Flag := True;
  if not Flag then Halt(17);
  Flag := not Flag;
  if Flag then Halt(18);
  I := not 0;
  if I <> -1 then Halt(19);

  WriteLn('NOT-NARROW-PASS');
end.
