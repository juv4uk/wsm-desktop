{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `SetLength(A, -1)` над динамічним масивом - Runtime error 201 (ERangeError).

  FPC 3.3.1 на від'ємній довжині динамічного масиву не затискає її до нуля,
  а завершує програму кодом 201. Кісточка затискала до нуля, тож програма
  йшла далі замість падіння. Для рядків FPC, навпаки, дає порожній рядок:
  `SetLength(S, -1)` -> `Length(S) = 0`, без помилки. Ця фікстура звіряє обидві
  межі: рядок доходить до кінця, масив - ні.

  Порівнюється stdout побайтово й код виходу (201). Діагностику FPC у stderr
  («Runtime error 201 at $…») harness свідомо не звіряє, як і для
  kernel_runerror і divide_by_zero. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_dynarray_setlength_negative;

var
  S: string;
  A: array of LongInt;

begin
  WriteLn('start');
  S := 'abc';
  SetLength(S, -1);
  WriteLn('str len=', Length(S));
  SetLength(A, 3);
  A[0] := 1;
  WriteLn('arr len=', Length(A));
  SetLength(A, -1);
  WriteLn('never printed: array negative length must stop the program');
end.
