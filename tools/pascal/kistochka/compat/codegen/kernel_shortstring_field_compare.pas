{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ShortString-поле запису, елемент масиву й розіменований вказівник як
  рядковий операнд: порівняння з літералом та іншим рядком, конкатенація.
  Доти IsStringOperand, IsStringOperandNode і EmitStringOperandAddress знали
  лише голе ім'я (FindSymbol), тож `Rec.S <> 'текст'` і `Rec.S + '!'`
  відмовляли ceTypeMismatch, хоч `T := Rec.S` і `Length(Rec.S)` працювали. }
program kernel_shortstring_field_compare;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TRec = record
    A: LongInt;
    S: string[15];
  end;
  TArr = record
    Names: array[0..2] of string[8];
  end;
  TPtr = ^TRec;

var
  R, Q: TRec;
  A: TArr;
  P: TPtr;
  T: string[15];
begin
  R.A := 1;
  R.S := 'hi';
  if R.S <> 'hi' then Halt(1);
  if R.S = 'no' then Halt(2);
  if not (R.S < 'hz') then Halt(3);
  if R.S > 'zz' then Halt(4);
  T := R.S;
  if T <> R.S then Halt(5);
  Q := R;
  if Q.S <> 'hi' then Halt(6);
  T := R.S + '!';
  if T <> 'hi!' then Halt(7);
  P := @R;
  if P^.S <> 'hi' then Halt(8);
  A.Names[0] := 'aa';
  A.Names[1] := 'bb';
  if A.Names[0] <> 'aa' then Halt(9);
  if A.Names[1] <= A.Names[0] then Halt(10);
  T := A.Names[0] + A.Names[1];
  if T <> 'aabb' then Halt(11);
end.
