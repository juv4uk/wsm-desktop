{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик-оператор функц╕╖, що поверта╓ запис: значення в╕дкидають, але
  м╕сце п╕д нього все одно потр╕бне. Доти К╕сточка не передавала
  прихованого вказ╕вника на призначення, ╕ п╕дпрограма писала за
  вказ╕вником, якого н╕хто не давав: образ псував пам'ять ╕ падав.
  Ф╕кстура перев╕ря╓ ╕ сам виклик, ╕ те, що сус╕дн╕й запис лишився ц╕лий.
  FPC прийма╓ цю програму й завершу╓ться з 0 - К╕сточка ма╓ дати те саме. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}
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
