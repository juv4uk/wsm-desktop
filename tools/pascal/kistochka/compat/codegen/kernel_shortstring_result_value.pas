{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик із результатом-ShortString у позиції значення: Write, WriteLn і
  присвоєння.

  ShortString повертається прихованим вказівником на призначення, а не в
  rax. У присвоєнні S := F(...) адресу призначення клав викликач, і все
  працювало. Але там, де значення читають як аргумент (WriteLn(F(...))),
  адреси призначення не було ні в кого: підпрограма писала блок за
  адресою, якої їй не передали. Кісточка приймала файл і друкувала
  "syntax accepted", а образ падав на segfault - це гірше за відмову.

  Стіна стоїть у власних джерелах: kistochka_kernel_report.pas:107
  оголошує CodeErrorName(Code): ShortString і віддає його далі як
  значення (рядки 411 і 419), тож без цієї гілки звіт ядра не портується
  ніколи.

  Фікстура перевіряє: кілька викликів в одному WriteLn, Write без
  переводу рядка, порожній результат, результат із змінної, гілку case з
  else (форма CodeErrorName) і цикл, у якому тимчасовий буфер не
  накопичується на стеку. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_shortstring_result_value;

type
  TCode = (ceNotProgram, ceUnsupported, ceUnknownName);

{ Форма CodeErrorName із kistochka_kernel_report.pas. }
function CodeName(Code: TCode): ShortString;
begin
  case Code of
    ceNotProgram: CodeName := 'ceNotProgram';
    ceUnsupported: CodeName := 'ceUnsupported';
    ceUnknownName: CodeName := 'ceUnknownName';
  else
    CodeName := 'ceNone';
  end;
end;

{ Порожній результат - окремий випадок: довжина в [0] дорівнює нулю, і
  Write мусить не надрукувати жодного байта. }
function EmptyOr(Flag: Boolean): ShortString;
begin
  if Flag then
    EmptyOr := ''
  else
    EmptyOr := 'nonempty';
end;

{ Результат через локальну змінну, а не літерал. }
function Echo(const Value: ShortString): ShortString;
var
  Local: ShortString;
begin
  Local := Value;
  Echo := Local;
end;

{ Довший за короткий літерал результат: 40 байтів. }
function Banner: ShortString;
begin
  Banner := '0123456789012345678901234567890123456789';
end;

{ Рекурсія: буфер живе в рамці кожного виклику, а не в одному спільному
  місці, тож глибший виклик не псує значення зовнішнього. }
function Rep(Count: LongInt): ShortString;
begin
  if Count <= 0 then
    Rep := 'z'
  else
    Rep := Rep(Count - 1);
end;

var
  I, Steps: LongInt;
  S: ShortString;

begin
  { Кілька викликів в одному WriteLn: кожен бере власний тимчасовий буфер. }
  WriteLn(CodeName(ceNotProgram), '/', CodeName(ceUnsupported), '/',
    CodeName(ceUnknownName));
  WriteLn('[', EmptyOr(True), '][', EmptyOr(False), ']');
  WriteLn(Echo('echoed'), ' ', Banner);

  { Write без переводу рядка, потім WriteLn із порожнім викликом. }
  Write(CodeName(ceUnsupported));
  Write(EmptyOr(True));
  WriteLn('!');
  Write(EmptyOr(True));
  WriteLn(EmptyOr(True));

  { Рекурсія в позиції значення й у `const ShortString`-параметрі. }
  WriteLn('[', Rep(6), ']');
  WriteLn(Echo(Rep(4)));

  { Присвоєння з виклику лишається як було. }
  S := CodeName(ceUnknownName);
  WriteLn(S);
  S := Echo(EmptyOr(True));
  WriteLn('[', S, ']');

  { Цикл: тимчасовий буфер звільняється після кожного аргументу, тож
    стек не росте. Двадцять тисяч ітерацій дали б зсув на 5 МБ. }
  Steps := 0;
  for I := 1 to 20000 do
  begin
    if I mod 5000 = 0 then
    begin
      WriteLn('step ', I, ' ', CodeName(ceNotProgram));
      Inc(Steps);
    end;
  end;
  WriteLn('steps ', Steps);
end.
