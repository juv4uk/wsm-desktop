{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конкатенація ShortString (`+` над рядковими значеннями).

  Стіна самозбірки: два власні джерела Кісточки - kistochka_kernel_report.pas
  і kistochka_koi8u_literals.pas - тримаються на SysUtils/Classes, і поки їх
  не переведено на сисколли, шлях до їхнього тексту лежить через `+`:
  `IncludeTrailingPathDelimiter(Dir) + SR.Name`, `BaseDir + Name`. До цієї
  фікстури Кісточка такий вираз відхиляла (`ceTypeMismatch`), хоч FPC його
  приймає - і друкує зчеплений рядок.

  Що перевіряється:

  - змінна + змінна, змінна + літерал, літерал + змінна, ланцюг із трьох
    частин - той самий результат, що в FPC;
  - результат можна присвоїти: і `string` (255), і вужчому `string[10]` -
    з обрізанням до місткості призначення, як робить FPC;
  - сума довжин понад 255 обрізається до 255 (перевірено на 200 + 100);
  - конкатенація з порожньою часткою не додає байтів;
  - результат-ShortString функції теж бере участь у `+`;
  - те саме в циклі на 300 ітерацій: кожна конкатенація бере місце в арені
    один раз на місце в коді, а не на ітерацію.

  Межа, якої тут свідомо немає: конкатенація як аргумент `const ShortString`
  (`P(S + 'c')`) - Кісточка поки відмовляє, а не передає блок навмання. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_shortstring_concat;

var
  A, B, C: ShortString;
  Narrow: string[10];
  I: LongInt;

function Echo(const Value: ShortString): ShortString;
begin
  Echo := Value;
end;

begin
  A := 'ab';
  B := 'cd';

  WriteLn(A + B);
  WriteLn(A + 'cd');
  WriteLn('ab' + B);
  WriteLn(A + B + A);
  WriteLn('<' + A + '>');
  WriteLn(A + #10 + 'x');

  C := A + B;
  if Length(C) <> 4 then Halt(1);
  if (C[1] <> 'a') or (C[2] <> 'b') or (C[3] <> 'c') or (C[4] <> 'd') then
    Halt(2);

  C := '';
  C := C + 'z';
  if (Length(C) <> 1) or (C[1] <> 'z') then Halt(3);

  Narrow := A + 'cdefghijklmnop';
  if Length(Narrow) <> 10 then Halt(4);
  if (Narrow[1] <> 'a') or (Narrow[2] <> 'b') or (Narrow[10] <> 'j') then
    Halt(5);
  WriteLn(Narrow, '|', Length(Narrow));

  C := Echo(A) + 'g';
  if (Length(C) <> 3) or (C[1] <> 'a') or (C[2] <> 'b') or (C[3] <> 'g') then
    Halt(6);

  C := '';
  for I := 1 to 300 do
    C := C + 'x';
  if Length(C) <> 255 then Halt(7);
  WriteLn(Length(C));

  WriteLn('ok');
end.
