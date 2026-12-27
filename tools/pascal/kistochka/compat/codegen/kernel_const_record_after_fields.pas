{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Запис-стала в масиві, коли перед типом запису вже оголошено інший запис.

  Стіна: ui/src/vy_cells.pas:133 - `const BoxDefs: array[0..43] of TBoxDef =
  ((Code: $2500; L: 1; ...), ...)`. Поля всіх записів лежать в одній
  таблиці Fields, тож у TBoxDef перше поле має індекс не 0 (перед ним
  поля попередніх записів модуля). Кодогенератор перевіряв «кожне
  наступне поле рівно на 1 більше», почавши з -1, і відкидав навіть
  правильний суміжний префікс: ceTypeMismatch на першому елементі.

  Тепер відлік іде від FirstField цього запису. Тут два записи: TCell
  (його поля займають перші індекси) і TBoxDef; стала-масив TBoxDef
  мусить збиратися й давати той самий вивід, що FPC. }
{$mode fpc}
program kernel_const_record_after_fields;

type
  TCell = record
    Ch: LongInt;
    Attr: LongInt;
  end;

  TBoxDef = record
    Code: LongInt;
    L, R, U, D: Byte;
  end;

const
  BoxDefs: array[0..2] of TBoxDef = (
    (Code: $2500; L: 1; R: 1; U: 0; D: 0),
    (Code: $2502; L: 0; R: 0; U: 1; D: 1),
    (Code: $253C; L: 1; R: 1; U: 1; D: 1));

var
  C: TCell;
  B: TBoxDef;
  I, Sum: LongInt;
begin
  C.Ch := 65;
  C.Attr := 1;
  WriteLn(C.Ch, ' ', C.Attr);

  Sum := 0;
  for I := 0 to High(BoxDefs) do
  begin
    WriteLn(BoxDefs[I].Code, ' ', BoxDefs[I].L, ' ', BoxDefs[I].R, ' ',
      BoxDefs[I].U, ' ', BoxDefs[I].D);
    Sum := Sum + BoxDefs[I].Code;
  end;
  WriteLn('sum=', Sum);

  B := BoxDefs[2];
  if B.Code <> $253C then Halt(1);
  if (B.L <> 1) or (B.R <> 1) or (B.U <> 1) or (B.D <> 1) then Halt(2);
  if BoxDefs[0].L <> 1 then Halt(3);
  if BoxDefs[1].D <> 1 then Halt(4);
  if Sum <> $2500 + $2502 + $253C then Halt(5);

  WriteLn('ok');
  Halt(0);
end.
