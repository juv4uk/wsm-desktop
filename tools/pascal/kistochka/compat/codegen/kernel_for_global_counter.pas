{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ for над ГЛОБАЛЬНИМ лічильником усередині підпрограми.
  У FPC місце оголошення лічильника нічого не міняє: глобальна `I` у
  процедурі поводиться так само, як локальна. Кісточка відмовляла
  (`ceUnsupported`) на самому заголовку `for I := ...` — ця фікстура
  тримає те, що відмову знято, і що семантика збігається з FPC.

  Значення лічильника ПІСЛЯ циклу тут свідомо не перевіряється: мова
  лишає його невизначеним, і FPC 3.2.2 та FPC 3.3.1 роблять по-різному
  (`for I := 3 downto 1` лишає 1 у 3.2.2 і 0 у 3.3.1). Фікстура
  проганяється обома компіляторами, тож спирається лише на визначене:
  що цикл пише саме в глобальну (видно з виклику в тілі), що вкладені
  цикли не псують зовнішній, і що `Break` виходить на потрібній ітерації.
  Саме на цьому трималася самозбірка драйвера: `WriteAst` у
  `kistochka.lpr` крутить `for I := 0 to Value.Count - 1 do` над
  глобальною `I`. }
{$mode objfpc}{$H-}
program kernel_for_global_counter;

var
  I, Sum, Seen: LongInt;

{ Тіло циклу кличе підпрограму, і вже вона читає глобальну `I`. Якщо цикл
  пише не в ту змінну (або виклик збиває базу глобальних), тут буде не те
  число: Note бачить рівно те, що цикл записав на цій ітерації. }
procedure Note;
begin
  Seen := Seen + I;
end;

procedure SumTo(N: LongInt);
begin
  Sum := 0;
  for I := 1 to N do
    Sum := Sum + I;
end;

procedure SumDown(N: LongInt);
begin
  Sum := 0;
  for I := N downto 1 do
    Sum := Sum + I;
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
end;

procedure VisibleFromCall;
begin
  Seen := 0;
  for I := 1 to 4 do
    Note;                     { 1 + 2 + 3 + 4 }
  Sum := Seen;
end;

begin
  { 1+2+3+4 = 10 }
  SumTo(4);
  if Sum <> 10 then
    Halt(1);

  { 3+2+1 = 6 }
  SumDown(3);
  if Sum <> 6 then
    Halt(2);

  { (11+12+13) + (21+22+23) = 102 }
  Nested;
  if Sum <> 102 then
    Halt(3);

  { три ітерації до Break }
  EarlyExit;
  if Sum <> 3 then
    Halt(4);

  { глобальна видима з виклику всередині тіла: 1+2+3+4 }
  VisibleFromCall;
  if Sum <> 10 then
    Halt(5);

  { Глобальна як лічильник у самій програмі — те саме, що й у підпрограмі }
  Sum := 0;
  for I := 0 to 4 do
    Sum := Sum + I;
  if Sum <> 10 then
    Halt(6);

  Halt(42);
end.
