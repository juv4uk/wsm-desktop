{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Січна для заміру "байтів на оператор": 50 однакових операторів
  R := R + 1. Стала частина (пролог, епілог, заголовок ELF) та сама, що
  в парній фікстурі, тож нахил між двома розмірами дає вартість одного
  оператора без неї. Див. issue #2422 і #2387.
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
