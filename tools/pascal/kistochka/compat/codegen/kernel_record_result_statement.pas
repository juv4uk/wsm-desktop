{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик-оператор функції, що повертає запис: значення відкидають, але
  місце під нього все одно потрібне. Доти Кісточка не передавала
  прихованого вказівника на призначення, і підпрограма писала за
  вказівником, якого ніхто не давав: образ псував пам'ять і падав.
  Фікстура перевіряє і сам виклик, і те, що сусідній запис лишився цілий.
  FPC приймає цю програму й завершується з 0 - Кісточка має дати те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_record_result_statement;

type
  TPair = record
    A, B: LongInt;
  end;

var
  Kept: TPair;
  Sum: LongInt;

function Make(X: LongInt): TPair;
begin
  Make.A := X;
  Make.B := X + 1;
end;

begin
  Kept.A := 7;
  Kept.B := 9;
  Make(5);
  Sum := 0;
  if Kept.A <> 7 then Inc(Sum, 1);
  if Kept.B <> 9 then Inc(Sum, 2);
  Halt(Sum);
end.
