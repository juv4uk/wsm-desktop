{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик підпрограми, оголошеної forward, із тіла, що стоїть ВИЩЕ за її тіло.
  Заголовок реєструє прохід заголовків, а рівень вкладеності ставить прохід
  тіл, тож слот, до якого виклик дійшов раніше, мусить мати рівень 0, а не
  чужий із попереднього модуля. Вкладена підпрограма тут навмисно: вона
  кладе в таблицю запис рівня 1. 2 -> 4, 3 -> 4, інакше Halt(1). }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
program kernel_forward_above;

function IsPart(N: LongInt): Boolean; forward;

function IsEven(N: LongInt): Boolean;
begin
  IsEven := IsPart(N);
end;

function IsPart(N: LongInt): Boolean;
begin
  IsPart := (N and 1) = 0;
end;

function Outer(N: LongInt): LongInt;
  function Twice(X: LongInt): LongInt;
  begin
    Twice := X * 2;
  end;
begin
  if IsEven(N) then
    Outer := Twice(N)
  else
    Outer := N + 1;
end;

begin
  if Outer(2) <> 4 then Halt(1);
  if Outer(3) <> 4 then Halt(1);
  Halt(40);
end.
