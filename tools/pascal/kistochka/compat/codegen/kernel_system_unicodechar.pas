{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `PUnicodeChar`, `UnicodeChar` і `TSystemCodePage` - вбудовані типи System FPC.

  Стіна збірки ядра: `kernel/src/wsm.rtlboot.pas:84` -

      procedure KernelUnicodeToAnsi(Source: PUnicodeChar; var Dest: RawByteString;
        CodePage: TSystemCodePage; Len: SizeInt);

  Кісточка їх не знала: `ResolveType` відмовляв `ceUnsupported` на `PUnicodeChar`
  у параметрі, і `wsm.rtlboot.pas` стояв на рядку 84.

  Розкладка FPC: `UnicodeChar` (і `WideChar`) - 16-бітний беззнаковий символ,
  `PUnicodeChar`/`PWideChar` - вказівник на нього (8 байтів), `TSystemCodePage` -
  16-бітне беззнакове число (High = 65535). Кісточка тримає всі три як `ttWord`
  (та сама розкладка, те саме `Ord`), а вказівники - як `PointerTo(ttWord)`.

  Що перевіряється:

  - `SizeOf(UnicodeChar) = 2`, `SizeOf(PUnicodeChar) = 8`, `SizeOf(P^) = 2`;
  - `SizeOf(TSystemCodePage) = 2` і значення 65001 (CP_UTF8);
  - запис і читання `P^` (через `@U` і через приведення
    `PUnicodeChar(Pointer(...))`, як `PUnicodeChar(Pointer(Dest))` у rtlboot);
  - приведення `UnicodeChar(65)` і `Byte(P^)`.

  Межа: `UnicodeChar` - це `ttWord`, тож символьний літерал у нього не
  присвоюється (`U := 'A'` - `ceTypeMismatch`, тоді як FPC приймає; див.
  `refuse_unicodechar_char_literal.pas.txt`). У rtlboot літерала немає:
  там `UnicodeChar(Ord(...) - 32)`.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_system_unicodechar;

var
  U: UnicodeChar;
  P: PUnicodeChar;
  CP: TSystemCodePage;
  B: Byte;

begin
  U := UnicodeChar(65);
  P := @U;
  CP := 65001;
  WriteLn(SizeOf(U), ' ', SizeOf(P), ' ', SizeOf(P^), ' ', Ord(P^));
  WriteLn(SizeOf(CP), ' ', CP);
  B := Byte(P^);
  WriteLn(B, ' ', Ord(U));
  P^ := UnicodeChar(66);
  WriteLn(Ord(U));
  P := PUnicodeChar(Pointer(@U));
  WriteLn(Ord(P^));
end.
