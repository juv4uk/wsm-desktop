{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Запис-стала в сталій-масиві: `const X: array[..] of TRec = ((Поле: v; ...), ...)`.

  Стіна: ui/src/vy_cells.pas:133 -
    const BoxDefs: array[0..43] of TBoxDef = (
      (Code: $2500; L: 1; R: 1; U: 0; D: 0), ...);
  Парсер знав дужки лише як вираз або список елементів масиву, тож `Code:`
  після `(` давало peUnexpectedToken (код 3, рядок 133, стовпець 10).
  Кодогенератор теж не мав гілки для елемента-запису: DeclareConstArray
  вимагав скалярний елемент і відмовляв ceUnsupported.

  Що зроблено: парсер приймає `(Ім'я: вираз; Ім'я: вираз)` як елемент
  сталої-масиву (вузол akExpression, діти - пари akConstDeclaration), а
  DeclareConstArray пише кожне поле своїм збереженням у його зсув у запису.

  Правило FPC 3.2.2, звірене тут: поля йдуть у порядку оголошення (інший
  порядок FPC відкидає: «Some fields coming before "L" were not
  initialized»), пропущені поля лишаються нулями, крапка з комою після
  останнього поля не обов'язкова.

  Що перевіряється: поля LongInt, Byte, Word; пропущені поля (нулі);
  крапка з комою після останнього поля; High(), індексація, читання поля,
  копія елемента в змінну-запис, стала-вираз у полі (300 + 1, 70000 mod
  65536), порівняння прочитаного. Вивід і код виходу звіряються з FPC. }
{$mode fpc}
program kernel_const_record_array;

type
  TBoxDef = record
    Code: LongInt;
    L, R: Byte;
    W: Word;
  end;

const
  BoxDefs: array[0..4] of TBoxDef = (
    (Code: $2500; L: 1; R: 1; W: 300),
    (Code: $2502; L: 0; R: 0; W: 301),
    (Code: $250C; L: 0; R: 1),
    (Code: $2550; L: 2; R: 2; W: 70000 mod 65536),
    (Code: $253C;));

var
  I: LongInt;
  B: TBoxDef;
  Sum: LongInt;

begin
  for I := 0 to High(BoxDefs) do
    WriteLn(BoxDefs[I].Code, ' ', BoxDefs[I].L, ' ', BoxDefs[I].R, ' ',
      BoxDefs[I].W);

  if BoxDefs[0].Code <> $2500 then Halt(1);
  if BoxDefs[0].W <> 300 then Halt(2);
  if BoxDefs[2].W <> 0 then Halt(3);
  if BoxDefs[4].L <> 0 then Halt(4);
  if BoxDefs[4].R <> 0 then Halt(5);
  if BoxDefs[4].Code <> $253C then Halt(6);
  if BoxDefs[3].W <> 4464 then Halt(7);

  { Копія елемента в змінну-запис і читання її полів. }
  B := BoxDefs[1];
  WriteLn(B.Code, ' ', B.L, ' ', B.R, ' ', B.W);
  if B.Code <> $2502 then Halt(8);
  if B.W <> 301 then Halt(9);

  { Поле бере участь у виразі, як звичайна змінна. }
  Sum := 0;
  for I := 0 to High(BoxDefs) do
    Sum := Sum + BoxDefs[I].Code;
  WriteLn('sum=', Sum);
  if Sum <> $2500 + $2502 + $250C + $2550 + $253C then Halt(10);

  WriteLn('ok');
  Halt(0);
end.
