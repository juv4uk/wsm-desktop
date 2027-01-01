{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SetLength над ShortString - як у FPC: довжина лежить у байті [0] блока,
  нового блока не треба.

  Стіна: `kernel/src/wsm.hwreport.pas:83` (`SetLength(WsmHwInfo.Vendor, 12)`,
  поле `string[12]`). Доти Кісточка знала SetLength лише для AnsiString і
  динамічного масиву, тож відмовляла ceTypeMismatch.

  Що перевіряється (вивід звіряється з FPC побайтово):
  - зменшення довжини зберігає початок рядка, а байти за новою довжиною
    лишаються на місці (Ord(S[6]) - це все ще 'f', не нуль);
  - збільшення в межах місткості ставить нову довжину й повертає ті самі
    байти;
  - SetLength(S, 0) дає порожній рядок;
  - те саме над полем запису.

  Чому тут немає N понад місткість і N < 0: FPC 3.3.1 і FPC 3.2.2 розходяться.
  Закріплений у ядрі 3.3.1 обрізає N до оголошеної місткості й дає 0 для
  N < 0 (`string[12]` із SetLength(S, 30) має довжину 12, SetLength(S, -4) -
  0). FPC 3.2.2, яким збирає Bazar, не дивиться на місткість: 30 і 252
  (молодший байт). Якби фікстура це друкувала, вона перевіряла б версію
  компілятора, а не Кісточку, і один із двох прогонів codegen.sh був би
  червоний завжди. Кісточка тримає поведінку 3.3.1 - того компілятора, під
  який іде самозбірка й корпус ядра. }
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
  WriteLn(Length(S), ' [', S, '] ', Ord(S[6]));
  SetLength(S, 12);
  WriteLn(Length(S), ' [', S, ']');
  SetLength(S, 0);
  WriteLn(Length(S), ' [', S, ']');

  SetLength(R.Vendor, 12);
  for I := 1 to 4 do
    R.Vendor[I] := Chr(Ord('A') + I);
  WriteLn('[', R.Vendor, ']');
  SetLength(R.Vendor, 2);
  WriteLn('[', R.Vendor, ']');
end.
