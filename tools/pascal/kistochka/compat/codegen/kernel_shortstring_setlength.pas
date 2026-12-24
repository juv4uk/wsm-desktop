{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SetLength над ShortString - як у FPC: довжина лежить у байті [0] блока,
  нового блока не треба.

  Стіна: `kernel/src/wsm.hwreport.pas:83` (`SetLength(WsmHwInfo.Vendor, 12)`,
  поле `string[12]`). Доти Кісточка знала SetLength лише для AnsiString і
  динамічного масиву, тож відмовляла ceTypeMismatch.

  Що перевіряється (вивід звіряється з FPC побайтово):
  - зменшення довжини зберігає початок рядка, а байти за новою довжиною
    лишаються на місці (Ord(S[6]) - це все ще 'f', не нуль);
  - FPC не обрізає N до оголошеної місткості: `string[12]` із
    SetLength(S, 30) має довжину 30 (fpc_ShortStr_SetLength пише байт [0]
    і не питає межі типу);
  - N > 255 обрізається до 255 - довжина ShortString уміщається в байт;
  - N < 0 не дає нуля: воно лягає молодшим байтом, як chr(N) у FPC
    (-4 -> 252, -1 -> 255, -256 -> 0);
  - те саме над полем запису.

  Рядок друкується лише тоді, коли довжина не більша за місткість: інакше
  вивід читав би пам'ять за буфером, і збіг із FPC був би випадковим. }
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
  SetLength(S, 30);
  WriteLn(Length(S));
  SetLength(S, 255);
  WriteLn(Length(S));
  SetLength(S, 256);
  WriteLn(Length(S));
  S := 'xyz';
  SetLength(S, -4);
  WriteLn(Length(S));
  SetLength(S, -1);
  WriteLn(Length(S));
  SetLength(S, -256);
  WriteLn(Length(S));
  S := 'xyz';
  SetLength(S, 0);
  WriteLn(Length(S), ' [', S, ']');

  SetLength(R.Vendor, 12);
  for I := 1 to 4 do
    R.Vendor[I] := Chr(Ord('A') + I);
  WriteLn('[', R.Vendor, ']');
  SetLength(R.Vendor, 2);
  WriteLn('[', R.Vendor, ']');
end.
