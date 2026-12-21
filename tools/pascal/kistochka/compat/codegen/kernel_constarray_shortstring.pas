{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Тип╕зована стала-масив рядк╕в: `const M: array[0..N] of ShortString = (...)`.

  Ст╕на самозб╕рки: `kistochka_kernel_report.pas` трима╓ маски пошуку в
  `ScanMasks: array[0..1] of string = ('*.pas', '*.lpr')`. У режим╕ FPC
  (`{$H-}`) `string` - це ShortString, тож перша половина т╕╓╖ ст╕ни - саме
  стала-масив рядк╕в. Доти К╕сточка в╕дмовляла на н╕й (`ceUnsupported`), хоч
  FPC прийма╓: у елемента ShortString нема╓ скалярного типу, а стара перев╕рка
  вимагала р╕вно його.

  Що перев╕ря╓ться:

  - кожен елемент лежить у стал╕й т╕╓ю самою розкладкою, що зм╕нна ShortString:
    256 байт╕в, `[0]` - довжина, `[1..255]` - байти, решта - нул╕;
  - елемент чита╓ться як звичайний ShortString: у `const`-параметр, у `WriteLn`,
    подв╕йною ╕ндексац╕╓ю `M[K][J]`;
  - порожн╕й л╕терал да╓ елемент з довжиною 0;
  - кириличн╕ байти л╕терала (KOI8-U) проходять без перекодування - так само,
    як у FPC.

  Меж╕ цього кроку: елементом може бути лише рядковий л╕терал (будь-що ╕нше -
  `ceTypeMismatch`, бо стала не може читати зм╕нну), ╕ `Length(M[K])` просто
  на елемент╕ лиша╓ться окремою ст╕ною - вона ╓ й для звичайного масиву, тож
  довжину тут м╕ря╓ `Show`, який прийма╓ `const ShortString`.

  Пор╕вню╓ться весь stdout побайтово й код виходу; FPC ╕ К╕сточка мусять дати
  те саме. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}
program kernel_constarray_shortstring;

const
  Masks: array[0..2] of ShortString = ('*.pas', '', '*.lpr');
  Words: array[0..1] of ShortString = ('К╕сточка', 'ядро');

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
