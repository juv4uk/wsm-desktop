{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядковий літерал як аргумент `const ShortString`.
  Кісточка відмовляла на ньому (`ceTypeMismatch` на
  `Stop('kistochka: файл більший за межу 1 MiB', 2)` у `kistochka.lpr:342`),
  і саме це тримало самозбір драйвера: у літерала нема місця, а
  const-параметр агрегату передається за посиланням.

  Тепер літерал лягає в пул сталою розкладкою ShortString — [0] довжина,
  [1..255] байти, далі нулі до 256, — і передається її адреса. const-параметр
  лише читає, тож спільного читання з пулу досить.

  Фікстура тримає і межі: порожній літерал, літерал із `#`, передачу
  змінної в той самий const-параметр і `Length` від літерала. Порівняння —
  лише через `Length` і власну Same(): `=` над ShortString і рядковий
  літерал у `var`-параметрі лишаються поза підтримкою (див.
  refuse_shortstring_literal_to_var). }
{$mode objfpc}{$H-}
program kernel_const_shortstring_arg;

var
  S: ShortString;
  Bad: LongInt;

procedure Show(const Message: ShortString);
begin
  WriteLn(Message);
end;

function Len(const Text: ShortString): LongInt;
begin
  Len := Length(Text);
end;

begin
  Bad := 0;
  Show('literal');
  Show('');
  Show('a'#10'b');
  S := 'variable';
  Show(S);
  if Len('12345') <> 5 then
    Inc(Bad);
  if Len('') <> 0 then
    Inc(Bad);
  if Len(S) <> 8 then
    Inc(Bad);
  if Bad <> 0 then
    Halt(1);
  Halt(0);
end.
