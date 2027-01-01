{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Приведення до власного типу-переліку як індекс масиву: `A[TCode(I)]`.

  FPC приймає приведення до переліку всюди, де чекають порядкове значення.
  Кісточка відмовляла `ceUnknownName`: у гілці виклику-приведення
  (`CastExpression`) тип брався лише з `TypeByName`, а той знає тільки
  вбудовані скаляри (Byte, Word, LongInt, Char...). Ім'я переліку давало
  `ttNone`, і вираз провалювався в «невідоме ім'я» - хоч ім'я оголошене
  тут же, у тому самому файлі.

  Саме цю форму вживає `kistochka_kernel_report.pas`:
  `CodegenByCode[TCodeError(I)] := 0` - масив, індексований переліком, у
  циклі `for I := Ord(Low(TCodeError)) to Ord(High(TCodeError))`.

  Тепер приведення до переліку - це приведення до того скалярного типу,
  яким FPC зберігає перелік (у режимі fpc без компактного переліку - 
  LongWord, див. EnumDesc), тож звуження й розширення ті самі, що для
  явного приведення до цього скаляра.

  Фікстура перевіряє: запис через приведення, читання через приведення зі
  сталої, те саме місце у виразі (читання й запис), приведення змінної
  переліку в індекс і назад, і порожній випадок `Ord(Low(...))` -
  `Ord(High(...))` як межі циклу. Друкує масив і контрольну суму; код
  виходу - сума. Harness звіряє і stdout, і код із FPC. }
{$mode fpc}{$H+}
program kernel_enum_cast_index;

type
  TCode = (ceNone, ceUnsupported, ceUnknownName, ceTypeMismatch);

var
  Counts: array[TCode] of LongInt;
  I, Sum: LongInt;
  C: TCode;

begin
  { Запис через приведення: індекс приходить як LongInt, а масив
    індексований переліком. Межі - ті самі, що у звіті. }
  for I := Ord(Low(TCode)) to Ord(High(TCode)) do
    Counts[TCode(I)] := I * 10;

  { Читання через приведення зі сталої. }
  WriteLn(Counts[TCode(0)]);
  WriteLn(Counts[TCode(2)]);

  { Те саме місце у виразі: спершу читання, потім запис. }
  Counts[TCode(1)] := Counts[TCode(1)] + 5;
  WriteLn(Counts[TCode(1)]);

  { Приведення змінної переліку в індекс. }
  C := ceTypeMismatch;
  Counts[C] := Counts[C] + 1;
  WriteLn(Counts[C]);

  Sum := 0;
  for I := Ord(Low(TCode)) to Ord(High(TCode)) do
    Sum := Sum + Counts[TCode(I)];
  WriteLn(Sum);

  Halt(Sum and $7F);
end.
