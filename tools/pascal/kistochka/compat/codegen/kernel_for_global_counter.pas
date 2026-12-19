{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ for над ГЛОБАЛЬНИМ лічильником усередині підпрограми.
  У FPC місце оголошення лічильника нічого не міняє: глобальна `I` у
  процедурі поводиться так само, як локальна. Кісточка відмовляла
  (`ceUnsupported`) на самому заголовку `for I := ...` — ця фікстура
  тримає те, що відмову знято, і що семантика збігається з FPC:
  лічильник видно ззовні, після циклу він лишається на останній ітерації
  (`to` — на верхній межі, `downto` — на нижній), вкладені цикли не
  псують зовнішній, а `Break` лишає лічильник на місці виходу.
  Саме на цьому трималася самозбірка драйвера: `WriteAst` у
  `kistochka.lpr` крутить `for I := 0 to Value.Count - 1 do` над
  глобальною `I`. }
{$mode objfpc}{$H-}
program kernel_for_global_counter;

var
  I, Sum: LongInt;

procedure CountTo(N: LongInt);
var
  Inside: LongInt;
begin
  Sum := 0;
  for I := 1 to N do
    Sum := Sum + I;
  Inside := I;              { FPC лишає лічильник на останній ітерації }
  Sum := Sum + Inside;
end;

procedure CountDown(N: LongInt);
begin
  Sum := 0;
  for I := N downto 1 do
    Sum := Sum + I;
  Sum := Sum + I;           { після downto — на нижній межі }
end;

procedure Nested;
var
  J: LongInt;
begin
  Sum := 0;
  for I := 1 to 2 do          { зовнішній — глобальний }
    for J := 1 to 3 do        { внутрішній — локальний }
      Sum := Sum + I * 10 + J;
end;

procedure EarlyExit;
begin
  Sum := 0;
  for I := 0 to 9 do
  begin
    if I = 3 then
      Break;
    Sum := Sum + 1;
  end;
  Sum := Sum * 10 + I;        { I = 3: break не робить кроку }
end;

{ Тіло циклу кличе підпрограму: база глобальних (r15) мусить пережити виклик,
  інакше лічильник «переїде» на чуже місце. }
var
  Hits: LongInt;

procedure Bump;
begin
  Hits := Hits + 1;
end;

procedure WithCall;
begin
  Hits := 0;
  for I := 1 to 5 do
    Bump;
  Sum := Hits * 100 + I;
end;

begin
  { 1+2+3+4 = 10, лічильник після циклу = 4 }
  CountTo(4);
  if Sum <> 14 then
    Halt(1);

  { 3+2+1 = 6, лічильник після циклу = 1 }
  CountDown(3);
  if Sum <> 7 then
    Halt(2);

  { (11+12+13) + (21+22+23) = 102 }
  Nested;
  if Sum <> 102 then
    Halt(3);

  { 3 ітерації -> 3, лічильник 3 -> 33 }
  EarlyExit;
  if Sum <> 33 then
    Halt(4);

  { 5 викликів, лічильник 5 -> 505 }
  WithCall;
  if Sum <> 505 then
    Halt(5);

  { Глобальна як лічильник у програмі — те саме, що й у підпрограмі }
  Sum := 0;
  for I := 0 to 4 do
    Sum := Sum + 1;
  if (Sum <> 5) or (I <> 4) then
    Halt(6);

  Halt(42);
end.
