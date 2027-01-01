{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ `Length` елемента масиву AnsiString: `Length(A[K])`, де `A: array[..] of string`.

  У режимі H+ `string` - це AnsiString, тобто вісім байтів-вказівник на дані,
  а довжина лежить у заголовку перед ними. `Length` над змінною та над
  результатом виклику Кісточка вже вміла, а над елементом масиву відмовляла
  `ceUnsupported`: гілка для `akIndexExpression` приймала лише `ShortString` і
  не знала про AnsiString. Саме цю форму вживає `kistochka_kernel_report.pas`:
  `Length(DepSources[Count])`, де `DepSources: array[0..N-1] of AnsiString`.

  Фікстура перевіряє: сталий індекс, змінний індекс у циклі, порожній рядок,
  щойно занулений (nil) елемент і елемент, присвоєний зі змінної. Друкує
  довжини й суму, а код виходу - сума; harness звіряє і stdout, і код із FPC. }
{$mode fpc}{$H+}
program kernel_ansi_array_length;

const
  Count = 4;

var
  Names: array[0..Count - 1] of string;
  S: string;
  I, Total, Sum: LongInt;

begin
  Names[0] := 'alpha';            { 5 }
  Names[1] := 'be';               { 2 }
  Names[2] := '';                 { 0, порожній, не nil }
  Names[3] := 'delta';            { 5 }
  { Names[4] не чіпаємо: глобальний масив занулений, тож вказівник nil -
    для FPC це порожній рядок, і Length мусить дати 0, а не впасти. }

  { Сталий індекс. }
  if Length(Names[0]) <> 5 then Halt(1);
  if Length(Names[1]) <> 2 then Halt(2);
  if Length(Names[2]) <> 0 then Halt(3);
  if Length(Names[3]) <> 5 then Halt(4);
  if Length(Names[4]) <> 0 then Halt(5);   { nil - порожній }

  { Змінний індекс у циклі - та сама форма, що в звіті. }
  Sum := 0;
  for I := 0 to Count - 1 do
  begin
    WriteLn(Length(Names[I]));
    Sum := Sum + Length(Names[I]);
  end;

  { Елемент, присвоєний зі змінної, і Length після присвоєння. }
  S := 'gamma';
  Names[1] := S;
  if Length(Names[1]) <> 5 then Halt(6);
  Total := 0;
  for I := 0 to Count - 1 do
    Total := Total + Length(Names[I]);   { 5 + 5 + 0 + 5 = 15 }
  WriteLn(Total);
  if Total <> 15 then Halt(7);

  Halt(Total);
end.
