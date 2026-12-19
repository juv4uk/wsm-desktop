{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ GetMem першим аргументом вимагає змінну-вказівник. Ціле тут — помилка
  типів, а не мовчазний запис адреси в LongInt: Кісточка відмовляє, ELF
  не створюється. }
{$mode objfpc}{$H-}
program refuse_getmem_not_pointer;

var
  Count: LongInt;

begin
  GetMem(Count, 8);
  Halt(0);
end.
