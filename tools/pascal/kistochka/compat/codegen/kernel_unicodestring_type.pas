{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `UnicodeString` - вбудований 16-бітний рядок System FPC.

  Стіна збірки ядра: `kernel/src/wsm.rtlboot.pas:101` -

      procedure KernelAnsiToUnicode(Source: PAnsiChar; CodePage: TSystemCodePage;
        var Dest: UnicodeString; Len: SizeInt);

  Кісточка не знала цього імені: `ResolveType` відмовляв `ceUnsupported` на
  `UnicodeString` у параметрі, і `wsm.rtlboot.pas` стояв на рядку 101.

  Розкладка FPC для x86-64: змінна `UnicodeString` - вісім байтів, вказівник
  на дані з заголовком перед ними (як в `AnsiString`), але елемент 16-бітний,
  а довжина в заголовку - в БАЙТАХ, тобто вдвічі більша за `Length`. Тому це
  окремий опис (`dkUnicodeStr`), а не `dkAnsiStr`: інакше `Length` і
  `SetLength` поводились би як для однобайтового рядка й мовчки давали б
  неправильне число.

  Що перевіряється (усе, що Кісточка вже вміє для цього типу):

  - `SizeOf(S) = 8`;
  - `var`-параметр і `@D` у ньому - адреса слота, а не даних;
  - `Pointer(S)` - значення вказівника (порожній рядок - `nil`).

  Межа: операції над `UnicodeString` лишаються відмовою -
  `refuse_unicodestring_setlength.pas.txt` (це наступний рядок rtlboot, 104),
  `refuse_unicodestring_length.pas.txt` і
  `refuse_unicodestring_literal.pas.txt`.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}
program kernel_unicodestring_type;

var
  S: UnicodeString;
  P: Pointer;

procedure Take(var D: UnicodeString);
begin
  P := @D;
end;

begin
  WriteLn(SizeOf(S));
  P := @S;
  Take(S);
  WriteLn(P <> nil);
  P := Pointer(S);
  WriteLn(P = nil);
end.
