{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Межі масиву в полі запису: High(G.Cell) і Low(G.Cell).

  Стіна: ui/src/vy_cells.pas:85 -
    for I := 0 to High(G.Cell) do
      G.Cell[I].Ch := 32;
  де G: TCellGrid, а Cell - поле-масив `array[0..N-1] of TCell`. Гілка
  Low/High шукала ім'я лише як akIdentifier (символ змінної), а поле запису
  приходить вузлом akFieldExpression, тож `High(G.Cell)` давало ceTypeMismatch.
  Динамічний масив у полі вже був оброблений (довжина з заголовка), а сталий
  масив - ні.

  Що зроблено: якщо аргумент - поле, індекс або розіменування, його опис
  береться без емісії коду (AnsiOperandDesc), і для сталого масиву межі
  кладуться з дескриптора (Lo/Hi), як для імені масиву. Динамічний масив і
  далі йде своїм шляхом - йому потрібна довжина з заголовка.

  Що перевіряється: High/Low поля-масиву запису, поля-масиву елемента
  масиву (L[1].Items, межі 1..5), поле-масив у `var`-параметрі, цикл
  `for I := Low(G.Cell) to High(G.Cell)`, запис і читання елемента в тому
  ж циклі, High звичайного масиву-змінної (щоб не зламати старий шлях).
  Вивід і код виходу звіряються з FPC побайтово. }
{$mode fpc}
program kernel_high_low_field_array;

type
  TCell = record
    Ch: LongInt;
  end;
  TGrid = record
    Cols: LongInt;
    Cell: array[0..3] of TCell;
  end;
  TLine = record
    Items: array[1..5] of LongInt;
  end;

var
  G: TGrid;
  L: array[0..1] of TLine;
  Plain: array[2..7] of LongInt;
  I, Sum: LongInt;

procedure Fill(var G: TGrid);
var
  J: LongInt;
begin
  for J := Low(G.Cell) to High(G.Cell) do
    G.Cell[J].Ch := J + 10;
end;

begin
  WriteLn('grid ', Low(G.Cell), ' ', High(G.Cell));
  if Low(G.Cell) <> 0 then Halt(1);
  if High(G.Cell) <> 3 then Halt(2);

  WriteLn('line ', Low(L[1].Items), ' ', High(L[1].Items));
  if Low(L[1].Items) <> 1 then Halt(3);
  if High(L[1].Items) <> 5 then Halt(4);

  WriteLn('plain ', Low(Plain), ' ', High(Plain));
  if Low(Plain) <> 2 then Halt(5);
  if High(Plain) <> 7 then Halt(6);

  Fill(G);
  Sum := 0;
  for I := Low(G.Cell) to High(G.Cell) do
    Sum := Sum + G.Cell[I].Ch;
  WriteLn('sum ', Sum);
  if Sum <> 46 then Halt(7);

  WriteLn('ok');
  Halt(0);
end.
