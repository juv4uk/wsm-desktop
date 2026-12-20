{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Результат-запис із виклику в обох формах: Exit(G(...)) у функції, що
  повертає запис, і присвоєння R := G без дужок.

  Запис повертається прихованим вказівником, а не регістром: Exit(G) не
  можна ані прочитати в rax, ані скопіювати EmitStore. Тому викликач
  передає G адресу призначення - так само, як це робить звичайне
  присвоєння R := G().

  Саме ця конструкція тримала саморозбір: kistochka_codegen.pas:3031
  робить Exit(InSet(Node)) у function Binary(...): TExpr. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_exit_record_call;

type
  TPair = record
    A, B: LongInt;
  end;

  { Запис із полем-вказівником: перевіряє, що копіюється весь запис. }
  TBox = record
    Tag: Byte;
    Value: LongInt;
  end;

function MakePair(A, B: LongInt): TPair;
var
  P: TPair;
begin
  P.A := A;
  P.B := B;
  MakePair := P;
end;

{ Виклик без дужок приходить у дерево як ім'я, а не як виклик. }
function ZeroPair: TPair;
var
  P: TPair;
begin
  P.A := 0;
  P.B := 0;
  ZeroPair := P;
end;

{ Стіна: Exit(Виклик) у функції з результатом-записом. }
function PairOrZero(A: LongInt): TPair;
begin
  if A = 0 then
    Exit(ZeroPair);
  Exit(MakePair(A, A * 2));
end;

function BoxTag(Value: LongInt): TBox;
var
  R: TBox;
begin
  R.Tag := 7;
  R.Value := Value;
  BoxTag := R;
end;

{ Скалярний Exit(v) мусить лишитись як був. }
function ScalarExit(A: LongInt): LongInt;
begin
  if A < 0 then
    Exit(0);
  Exit(A + 1);
end;

var
  P: TPair;
  B: TBox;

begin
  P := PairOrZero(0);
  if (P.A <> 0) or (P.B <> 0) then
    Halt(1);

  P := PairOrZero(5);
  if (P.A <> 5) or (P.B <> 10) then
    Halt(2);

  { Присвоєння з виклику без дужок. }
  P := ZeroPair;
  if (P.A <> 0) or (P.B <> 0) then
    Halt(3);

  B := BoxTag(42);
  if (B.Tag <> 7) or (B.Value <> 42) then
    Halt(4);

  if ScalarExit(-3) <> 0 then
    Halt(5);
  if ScalarExit(1) <> 2 then
    Halt(6);
end.
