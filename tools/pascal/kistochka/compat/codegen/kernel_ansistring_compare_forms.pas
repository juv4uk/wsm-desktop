{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порівняння AnsiString, коли операнд - місце, а не просте ім'я.

  Стіна самозбірки: `kistochka_kernel_report.pas` шукає ім'я в списку
  рядків -

    for I := 0 to Count - 1 do
      if Items[I] = Value then ...

  де `Items: TReportList` - масив AnsiString. Доти Кісточка відмовляла
  `ceTypeMismatch` на такому порівнянні, хоч FPC його приймає: власний
  шлях байтового порівняння знав лише літерал, змінну, параметр і
  результат функції, а елемент масиву, поле запису й розіменований
  вказівник лишалися за бортом і доходили до запобіжника в Binary.

  Що перевіряється тут, побайтово в stdout і кодом виходу:
  - елемент масиву AnsiString проти літерала: `=`, `<>`, `<`, `>`;
  - елемент проти елемента й елемент проти параметра;
  - поле запису, поле через вказівник, поле в елементі масиву записів;
  - незаповнений елемент (nil) дорівнює порожньому рядку - як у FPC;
  - ціле в індексі лишається цілим: `Numbers[0] = Numbers[1]` не має
    піти в рядковий шлях і не має зламатися.

  Порівняння змісту, а не адрес: блоки в пам'яті різні, тож `=` над
  вказівниками дав би "різні" для однакових рядків. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_compare_forms;

type
  TEntry = record
    Name: AnsiString;
    Code: LongInt;
  end;
  PEntry = ^TEntry;

var
  Items: array[0..3] of AnsiString;
  Entries: array[0..1] of TEntry;
  Entry: TEntry;
  P: PEntry;
  Numbers: array[0..2] of LongInt;
  I, Hits: LongInt;

procedure Report(const Name: AnsiString; Flag: Boolean);
begin
  if Flag then
    WriteLn(Name, ':yes')
  else
    WriteLn(Name, ':no');
end;

{ Той самий цикл, що в kistochka_kernel_report.pas. }
function ListIndexOf(Count: LongInt; const Value: AnsiString): LongInt;
var
  J: LongInt;
begin
  ListIndexOf := -1;
  for J := 0 to Count - 1 do
    if Items[J] = Value then
    begin
      ListIndexOf := J;
      Exit;
    end;
end;

begin
  Items[0] := 'alpha';
  Items[1] := 'beta';
  Items[2] := '';
  Items[3] := 'alphabet';

  Report('element-eq', Items[0] = 'alpha');
  Report('element-ne', Items[0] <> 'beta');
  Report('element-lt', Items[0] < Items[3]);
  Report('element-gt', Items[3] > Items[1]);
  Report('element-empty', Items[2] = '');
  Report('element-same', Items[0] = Items[0]);

  Entry.Name := 'gamma';
  Report('field-eq', Entry.Name = 'gamma');
  P := @Entry;
  Report('deref-field-eq', P^.Name = 'gamma');
  Report('deref-field-ne', P^.Name <> 'delta');

  Entries[1].Name := 'omega';
  Report('record-array-field', Entries[1].Name = 'omega');
  Report('record-array-field-ne', Entries[1].Name <> 'alpha');

  Hits := 0;
  for I := 0 to 3 do
    if Items[I] = 'beta' then
      Inc(Hits);
  WriteLn('hits=', Hits);
  WriteLn('index=', ListIndexOf(4, 'alphabet'));
  WriteLn('missing=', ListIndexOf(4, 'zzz'));

  Numbers[0] := 5;
  Numbers[1] := 5;
  Numbers[2] := 7;
  Report('int-element-eq', Numbers[0] = Numbers[1]);
  Report('int-element-lt', Numbers[0] < Numbers[2]);

  if (Items[1] = 'beta') and (Items[0] <> 'beta') then
    Halt(0)
  else
    Halt(9);
end.
