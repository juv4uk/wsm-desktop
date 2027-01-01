{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Типізована стала-масив рядків: `const M: array[0..N] of ShortString = (...)`.

  Стіна самозбірки: `kistochka_kernel_report.pas` тримає маски пошуку в
  `ScanMasks: array[0..1] of string = ('*.pas', '*.lpr')`. У режимі FPC
  (`{$H-}`) `string` - це ShortString, тож перша половина тієї стіни - саме
  стала-масив рядків. Доти Кісточка відмовляла на ній (`ceUnsupported`), хоч
  FPC приймає: у елемента ShortString немає скалярного типу, а стара перевірка
  вимагала рівно його.

  Що перевіряється:

  - кожен елемент лежить у сталій тією самою розкладкою, що змінна ShortString:
    256 байтів, `[0]` - довжина, `[1..255]` - байти, решта - нулі;
  - елемент читається як звичайний ShortString: у `const`-параметр, у `WriteLn`,
    подвійною індексацією `M[K][J]`;
  - порожній літерал дає елемент з довжиною 0;
  - ASCII-літерали зберігаються в ShortString без зміни розкладки.
    UTF-8-літерал, переданий у const ShortString, перевіряє окрема
    kernel_const_shortstring_arg: FPC там запускається з cwstring.

  Межі цього кроку: елементом може бути лише рядковий літерал (будь-що інше -
  `ceTypeMismatch`, бо стала не може читати змінну). `Length(M[K])` просто на
  елементі був окремою стіною і знятий наступним кроком -
  `length_shortstring_array_element.pas`; тут довжину міряє `Show`, який
  приймає `const ShortString`, щоб ця фікстура лишалася про розкладку сталої.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_constarray_shortstring;

const
  Masks: array[0..2] of ShortString = ('*.pas', '', '*.lpr');
  Words: array[0..1] of ShortString = ('kernel', 'image');

procedure Show(const S: ShortString);
begin
  WriteLn('[', S, ']', Length(S));
end;

begin
  Show(Masks[0]);
  Show(Masks[1]);
  Show(Masks[2]);
  WriteLn(Masks[0][1], Masks[2][1], Masks[2][3]);
  Show(Words[0]);
  Show(Words[1]);
  WriteLn(Words[0], '+', Words[1]);
  Halt(Ord(Masks[2][3]) - 88);
end.
