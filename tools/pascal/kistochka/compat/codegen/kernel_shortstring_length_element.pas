{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Довжина елемента масиву ShortString: `Length(M[K])`.

  Ст╕на: `kistochka_kernel_report.pas` м╕ря╓ довжину масок пошуку просто на
  елемент╕ стало╖-масиву. К╕сточка в╕дмовляла (`ceUnsupported`), хоч FPC
  прийма╓: перев╕рка `Length` вимагала, щоб аргумент був р╕вно ╕менем
  зм╕ни, а елемент масиву - це вже ╕ндексац╕я. Та сама в╕дмова була й для
  звичайного `array[..] of ShortString`.

  Що перев╕ря╓ться:

  - `Length(Names[I])` на елемент╕ зм╕нно╖-масиву в цикл╕;
  - `Length(Masks[I])` на елемент╕ стало╖-масиву (стала лежить у глобальн╕й
    област╕, тож адреса елемента раху╓ться так само);
  - `Length(Slot.Name)` на пол╕ запису - та сама адреса, ╕нший крок;
  - порожн╕й елемент да╓ 0, кириличний л╕терал (KOI8-U) - свою байтову
    довжину без перекодування;
  - довжина входить у арифметику й у `Halt`, тож код виходу теж зв╕ря╓ться.

  Пор╕вню╓ться весь stdout побайтово й код виходу; FPC ╕ К╕сточка мусять
  дати те саме. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}
program kernel_shortstring_length_element;

type
  TSlot = record
    Tag: LongInt;
    Name: ShortString;
  end;

const
  Masks: array[0..2] of ShortString = ('*.pas', '', '*.lpr');

var
  Names: array[0..2] of ShortString;
  Slot: TSlot;
  I, Sum: LongInt;

begin
  Names[0] := 'ядро';
  Names[1] := '';
  Names[2] := 'kistochka.lpr';
  Sum := 0;
  for I := 0 to 2 do
  begin
    WriteLn(Length(Names[I]), ':', Length(Masks[I]));
    Sum := Sum + Length(Names[I]) + Length(Masks[I]);
  end;
  Slot.Tag := 7;
  Slot.Name := 'ramka';
  WriteLn(Length(Slot.Name), ' ', Slot.Tag, ' ', Sum);
  WriteLn(Masks[0][1], Names[0][1]);
  Halt(Length(Masks[0]) * 10 + Length(Masks[2]));
end.
