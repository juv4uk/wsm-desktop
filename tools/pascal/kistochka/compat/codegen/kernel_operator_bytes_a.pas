{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  С╕чна для зам╕ру "байт╕в на оператор": 50 однакових оператор╕в
  R := R + 1. Стала частина (пролог, еп╕лог, заголовок ELF) та сама, що
  в парн╕й ф╕кстур╕, тож нахил м╕ж двома розм╕рами да╓ варт╕сть одного
  оператора без не╖. Див. issue #2422 ╕ #2387.
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_operator_bytes_a;

var
  R: LongInt;

begin
  R := 0;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  if R <> 50 then
    Halt(1);
  Halt(0);
end.
