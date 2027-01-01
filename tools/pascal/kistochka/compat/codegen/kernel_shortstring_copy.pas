{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Copy(ShortString, Index, Count) — вбудована функція рядків.
  Кісточка відмовляла на ній (`ceUnknownName` на `Exit(Copy(Path, 1, K))`
  у `kistochka.lpr:227`), і саме це тримало самозбір драйвера.

  Кісточка підтримує Copy там, де призначення вже відоме — `X := Copy(...)`
  і `Exit(Copy(...))`; як значення в аргументі чи виразі — фікстура
  kernel_shortstring_copy_value (відмова refuse_copy_in_expression знята).
  Ця фікстура тримає рівно підтримані місця і семантику меж, як у FPC:
  Index < 1 зводиться до 1, Count <= 0 або Index > Length(S) дають '',
  довжина обрізається до Length(S) - Index + 1.

  Порівняння — власна Same() по байтах, а очікуваний рядок лежить у
  змінній Wanted. Ні `=`, ні `<>` над ShortString, ні рядковий літерал
  як аргумент `const ShortString` тут не вживаються: це окремі, ще не
  підтримані конструкції, і фікстура не має їх чіпати.

  Вивід друкується, а не лише звіряється кодом виходу: harness порівнює
  stdout байт у байт, тож видно і довжину, і самі байти. }
{$mode fpc}{$H-}
program kernel_shortstring_copy;

var
  Source, Part, Wanted: ShortString;
  I, Bad: LongInt;

function Same(const A, B: ShortString): Boolean;
var
  K: LongInt;
begin
  Same := False;
  if Length(A) <> Length(B) then
    Exit;
  for K := 1 to Length(A) do
    if A[K] <> B[K] then
      Exit;
  Same := True;
end;

{ Copy у присвоєнні локальній змінній і в Exit результату-ShortString. }
function Head(const S: ShortString; Count: LongInt): ShortString;
begin
  Exit(Copy(S, 1, Count));
end;

function Tail(const S: ShortString; From: LongInt): ShortString;
var
  R: ShortString;
begin
  R := Copy(S, From, Length(S) - From + 1);
  Tail := R;
end;

{ Ті самі межі, що в FPC: 0 і від'ємний Index читаються як 1. }
procedure Check(Index, Count: LongInt);
begin
  Part := Copy(Source, Index, Count);
  WriteLn('[', Part, ']');
  if not Same(Part, Wanted) then
    Bad := Bad + 1;
end;

begin
  Bad := 0;
  Source := 'abcdef';
  Part := '';
  Wanted := '';

  { Межі Copy — рівно те, що дає FPC 3.2.2/3.3.1 на тому самому вході. }
  Wanted := 'abc';
  Check(1, 3);
  Wanted := 'bcd';
  Check(2, 3);
  Wanted := 'def';
  Check(4, 10);                   { Count більший за лишок }
  Wanted := '';
  Check(10, 3);                   { Index за кінцем }
  Check(3, 0);                    { Count = 0 }
  Check(3, -1);                   { Count < 0 }
  Wanted := 'abc';
  Check(0, 3);                    { Index < 1 зводиться до 1 }
  Check(-2, 3);
  Wanted := 'abcdef';
  Check(1, 255);
  Wanted := '';
  Check(1, 0);

  { Copy через підпрограму: результат повертається прихованим вказівником. }
  Part := Head(Source, 2);
  WriteLn('[', Part, ']');
  Wanted := 'ab';
  if not Same(Part, Wanted) then
    Bad := Bad + 1;
  Part := Tail(Source, 5);
  WriteLn('[', Part, ']');
  Wanted := 'ef';
  if not Same(Part, Wanted) then
    Bad := Bad + 1;

  { Порожній рядок як джерело: будь-який Copy дає ''. }
  Source := '';
  Wanted := '';
  Check(1, 1);
  Check(0, 5);

  { Copy у циклі не псує ні джерело, ні призначення. }
  Source := 'abcdef';
  for I := 1 to 3 do
    Part := Copy(Source, I, 2);
  WriteLn('[', Part, ']');
  Wanted := 'cd';
  if not Same(Part, Wanted) then
    Bad := Bad + 1;

  { Кожен рядок вище звірено з FPC; тут лишається підсумок. }
  if Bad <> 0 then
    Halt(1);
  Halt(42);
end.
