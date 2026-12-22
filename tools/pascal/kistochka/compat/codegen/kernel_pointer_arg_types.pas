{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сумісність вказівників різних типів у FPC mode.

  Стіна самозбірки: `kistochka_koi8u_literals.pas` читав файл і каталог
  сисколами, бо SysUtils і Classes у підмножині немає. Буфер - масив байтів
  або символів, а лексер чекає `PChar`:

      LexerInit(L, @SourceBuffer[0], Total);   { SourceBuffer: array of Byte }
      Fd := OpenSyscall(PathZ(Path), ...);     { PChar := @PathBuffer[0] }

  FPC це приймав (вказівник - це вісім байтів, тип цілі задає ліва частина),
  а Кісточка відмовляла `ceTypeMismatch`: `AssignableDesc` вимагав рівно той
  самий тип вказівника, а `ReferenceArgument` для `const` - рівно той самий
  дескриптор. Тепер обидва місця дотримують правило FPC mode: будь-який
  вказівник сумісний з будь-яким іншим вказівником, а `var` лишається точно
  типовим (там місце змінюють, і підміна типу означала б запис не тієї ширини).

  Що перевіряється:

  - `PChar := @ByteArray[0]` і `PLongInt := @ByteArray[0]` - присвоєння;
  - `Pointer` в обидва боки лишається сумісним (регресія попередньої межі);
  - `@ByteArray[0]` як аргумент `PChar` за значенням і як `const PChar`;
  - розіменування й індексація читають ті самі байти, що в FPC.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_pointer_arg_types;

{ Аргумент за значенням: тип вказівника інший, ніж у місця. }
procedure ShowFirst(S: PChar);
begin
  WriteLn(S^);
end;

{ Аргумент `const`: адреса передається тим самим словом. }
function FirstOf(const S: PChar): Char;
begin
  FirstOf := S^;
end;

var
  Bytes: array[0..7] of Byte;
  Chars: array[0..7] of Char;
  P: PChar;
  L: PLongInt;
  U: Pointer;
  I: LongInt;
begin
  for I := 0 to 7 do
    Bytes[I] := Byte(65 + I);
  P := @Bytes[0];                        { ^Byte -> PChar }
  WriteLn(P^);
  WriteLn(P[3]);                         { індексація за типом PChar }
  L := @Bytes[0];                        { ^Byte -> PLongInt }
  WriteLn(LongWord(L^) and $FF);         { молодший байт: 65 }
  Chars[0] := 'z';
  U := @Chars[0];
  P := U;                                { Pointer -> PChar: регресія }
  WriteLn(P^);
  ShowFirst(@Bytes[0]);                  { ^Byte у параметр PChar }
  WriteLn(FirstOf(@Chars[0]));           { ^Char у const PChar }
  Halt(7);
end.
