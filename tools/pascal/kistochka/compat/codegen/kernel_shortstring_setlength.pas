{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SetLength над ShortString - як у FPC: довжина лежить у байті [0] блока,
  нового блока не треба.

  Стіна: `kernel/src/wsm.hwreport.pas:83` (`SetLength(WsmHwInfo.Vendor, 12)`,
  поле `string[12]`). Доти Кісточка знала SetLength лише для AnsiString і
  динамічного масиву, тож відмовляла ceTypeMismatch.

  Що перевіряється (вивід звіряється з FPC побайтово):
  - зменшення довжини зберігає початок рядка;
  - збільшення в межах місткості ставить нову довжину;
  - N більший за місткість обрізається до місткості (12 для string[12]);
  - N < 0 дає 0, як у FPC;
  - байти за новою довжиною не занулюються - FPC їх теж не чіпає;
  - те саме над полем запису. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_setlength;

type
  TRec = record
    Vendor: string[12];
  end;

var
  S: string[12];
  R: TRec;
  I: LongInt;

begin
  S := 'abcdefghijkl';
  WriteLn(Length(S), ' [', S, ']');
  SetLength(S, 5);
  WriteLn(Length(S), ' [', S, ']');
  SetLength(S, 12);
  WriteLn(Length(S));
  SetLength(S, 30);
  WriteLn(Length(S));
  SetLength(S, 0);
  WriteLn(Length(S), ' [', S, ']');
  S := 'xyz';
  SetLength(S, -4);
  WriteLn(Length(S), ' [', S, ']');

  SetLength(R.Vendor, 12);
  for I := 1 to 4 do
    R.Vendor[I] := Chr(Ord('A') + I);
  WriteLn('[', R.Vendor, ']');
  SetLength(R.Vendor, 2);
  WriteLn('[', R.Vendor, ']');
end.
