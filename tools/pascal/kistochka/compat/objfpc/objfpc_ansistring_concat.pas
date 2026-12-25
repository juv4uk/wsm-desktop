{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конкатенація AnsiString у режимі довгих рядків (H+).

  Доти Кісточка навмисно відмовляла: `refuse_ansistring_concat` пояснював це
  тим, що AnsiString у неї - незмінна стала в пулі, а результату конкатенації
  потрібен блок, яким він володіє. Тепер такий блок є: тимчасова арена
  підпрограми, заголовок як у літерала (кодова сторінка, розмір елемента,
  лічильник посилань -1, 64-бітна довжина). Лічильник -1 означає статичний
  блок: його не звільняють, як і літерал, тож подвійного звільнення немає, а
  арена належить рамці - рекурсія отримує власний блок.

  Що перевіряється (усе - те, чим ядро користується):

  - `S + T`, `S + 'x'`, `'x' + S`, `S + C`, `C + S` і три доданки;
  - `S := C` (символ у рядок) і `S := Chr(...)`;
  - `Length` від конкатенації та від результату виклику;
  - конкатенація як результат функції, що повертає `string`.

  Межа: дані результату вкладаються у 232 байти (заголовок 24 плюс
  термінатор); довше обрізається, як ShortString обрізається до 255. Ядро
  таких рядків не будує, і фікстура цю межу не розширює.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program objfpc_ansistring_concat;

function HexNibble(V: LongInt): Char;
begin
  if V < 10 then
    HexNibble := Chr(Ord('0') + V)
  else
    HexNibble := Chr(Ord('a') + V - 10);
end;

function Hex2(V: Byte): string;
begin
  Hex2 := HexNibble(V shr 4) + HexNibble(V and 15);
end;

function DecByte(V: Byte): string;
begin
  if V >= 100 then
    Result := Chr(Ord('0') + V div 100) + Chr(Ord('0') + (V div 10) mod 10) +
      Chr(Ord('0') + V mod 10)
  else if V >= 10 then
    Result := Chr(Ord('0') + V div 10) + Chr(Ord('0') + V mod 10)
  else
    Result := Chr(Ord('0') + V);
end;

var
  S, T: string;
  C: Char;
  Code: LongInt;

begin
  S := 'abc';
  T := 'de';
  C := '+';
  WriteLn(S + T);
  WriteLn(S + C);
  WriteLn(C + S);
  WriteLn('x' + T + '!');
  WriteLn(Length(S + T));
  WriteLn(Hex2(171));
  WriteLn(DecByte(7));
  WriteLn(DecByte(42));
  WriteLn(DecByte(255));
  WriteLn(Length(Hex2(255)));
  S := C;
  WriteLn(S);
  S := Chr(Ord('A') + 1);
  WriteLn(S);

  { Код виходу рахуємо з результату: якби байти розійшлися, різним був би й
    він, а не лише stdout. }
  Code := Length(S + T);
  Code := Code + Length(Hex2(171)) + Length(DecByte(255));
  Halt(Code);
end.
