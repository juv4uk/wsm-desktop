{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Присвоєння запису в елемент індексованого масиву: Items[1] := Items[0].
  Ловить три речі, на яких ламається наївна кодогенерація:
    * переносяться всі поля запису, а не лише перше;
    * індекс може бути викликом (Items[NewSlot] := ...) і рахується один раз;
    * самоприсвоєння та копіювання в сусідній елемент не псують джерело.
  Форма з власного джерела Кісточки: Descs[NewDesc] := Descs[0] (задача #2450). }
program kernel_record_indexed_assign;

{$mode objfpc}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TItem = record
    Tag: LongInt;
    Weight: LongInt;
    Flags: LongWord;
  end;

var
  Items: array[0..5] of TItem;
  Top, Code: LongInt;

function NewSlot: LongInt;
begin
  NewSlot := Top;
  Inc(Top);
end;

begin
  Items[0].Tag := 3;
  Items[0].Weight := 5;
  Items[0].Flags := 17;
  Top := 2;
  Items[NewSlot] := Items[0];
  Items[1] := Items[1];
  Code := Items[2].Tag * 100 + Items[2].Weight * 10 + LongInt(Items[2].Flags);
  Halt(Code mod 251);
end.
