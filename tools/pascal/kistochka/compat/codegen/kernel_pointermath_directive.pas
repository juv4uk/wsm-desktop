{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `{$POINTERMATH ON}`: індексація вказівника й арифметика над ним.

  Стіна самозбірки й збірки ядра: `kernel/src/wsm.kernel_komora.pas` має цю
  директиву в рядку 10, і лексер Кісточки відмовляв на ній (`peLexical`), хоч
  FPC її приймає. Через це модуль не розбирався зовсім, а шість модулів ядра,
  що тягнуть «Комору», стояли в DEP_BLOCKED - не через код, а через директиву.

  Що перевіряється:

  - `P[i]` читає й пише крізь вказівник (нижня межа 0, як у FPC);
  - індекс може бути будь-якого цілого типу, зокрема PtrUInt, як у ядрі;
  - тип елемента береться з типу вказівника (`PByte`, `PLongWord`);
  - `P[0]` - перший елемент, а не другий: зсув рахується від самого вказівника.

  Межа цього кроку: директива лише ЗНІМАЄ заборону. Форми, яких кодогенератор
  не вміє (`P + 1`, `P - P`, порівняння вказівників на «більше»), і далі
  відмовляють - обіцянка директиви виконується рівно настільки, наскільки її
  виконує код. `{$POINTERMATH OFF}` лишається відмовою: він навпаки забороняє
  індексацію, і прийняти його означало б дозволити `P[i]` там, де FPC відмовить.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$POINTERMATH ON}{$CODEPAGE UTF8}{$H-}
program kernel_pointermath_directive;

type
  PByte = ^Byte;
  PLongWord = ^LongWord;

var
  Buf: array[0..7] of Byte;
  Words: array[0..1] of LongWord;
  Bytes: PByte;
  Dwords: PLongWord;
  Index: PtrUInt;
  Sum: LongInt;

begin
  Bytes := PByte(@Buf[0]);
  for Index := 0 to 7 do
    Bytes[Index] := Index * 3;
  Sum := 0;
  for Index := 0 to 7 do
    Sum := Sum + Bytes[Index];
  WriteLn(Sum);
  WriteLn(Bytes[0], ' ', Bytes[7]);
  { Індекс типу PtrUInt - так індексує ядро. }
  Index := 5;
  WriteLn(Bytes[Index]);
  Bytes[Index] := 200;
  WriteLn(Bytes[5]);

  Dwords := PLongWord(@Words[0]);
  Dwords[0] := 7;
  Dwords[1] := 9;
  WriteLn(Words[0], ' ', Words[1]);
  WriteLn(Dwords[0] + Dwords[1]);

  { Той самий вказівник, зсунутий вручну: P[0] - перший елемент. }
  Bytes := PByte(@Buf[3]);
  WriteLn(Bytes[0], ' ', Bytes[1]);
  Halt(Sum - 84);
end.
