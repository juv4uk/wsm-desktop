{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_packrecords1;
{ Стеля вирівнювання запису: PACKRECORDS 1, 2, 4 і packed record дають ту
  саму розкладку, що й у FPC. Дзеркало tools/pascal/wsm_komora_types.pas:
  саме через PACKRECORDS 1 цей модуль не розбирався, і три модулі ядра
  стояли в DEP_BLOCKED. Друкуються всі шість розмірів, щоб збігся не лише
  сумарний код виходу. }
{$PACKRECORDS 1}
type
  TOne = record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
    Ch: Char;
  end;
{$PACKRECORDS 2}
  TTwo = record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
  end;
{$PACKRECORDS 4}
  TFour = record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
  end;
{$PACKRECORDS DEFAULT}
  TNat = record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
  end;
  TNest = record
    A: Byte;
    Inner: TOne;
    B: Byte;
  end;
  TPacked = packed record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
  end;
begin
  WriteLn(SizeOf(TOne), ' ', SizeOf(TTwo), ' ', SizeOf(TFour), ' ',
    SizeOf(TNat), ' ', SizeOf(TNest), ' ', SizeOf(TPacked));
end.
