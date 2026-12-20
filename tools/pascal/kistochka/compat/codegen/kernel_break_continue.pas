{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Break і Continue у while, for і repeat, зокрема у вкладених циклах.
  У FPC break виходить із найближчого циклу, а continue переходить до
  наступної ітерації: у while - до перевірки умови, у for - до кроку
  лічильника, у repeat - до перевірки умови в кінці тіла. Код виходу мусить
  збігатися з Кісточкою. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_break_continue;

var
  I, J, S: LongInt;

begin
  { for + break: виходимо, коли лічильник дійшов до 3. }
  S := 0;
  for I := 0 to 9 do
  begin
    if I = 3 then
      Break;
    S := S + 1;
  end;
  if S <> 3 then
    Halt(1);

  { for + continue: пропускаємо парні. }
  S := 0;
  for I := 0 to 9 do
  begin
    if (I mod 2) = 0 then
      Continue;
    S := S + 1;
  end;
  if S <> 5 then
    Halt(2);

  { while + break. }
  S := 0;
  I := 0;
  while I < 10 do
  begin
    if I = 4 then
      Break;
    S := S + 1;
    I := I + 1;
  end;
  if S <> 4 then
    Halt(3);

  { while + continue: лічильник крутимо до інкремента, інакше цикл зациклиться. }
  S := 0;
  I := 0;
  while I < 10 do
  begin
    J := I;
    I := I + 1;
    if (J mod 3) = 0 then
      Continue;
    S := S + 1;
  end;
  if S <> 6 then
    Halt(4);

  { repeat + break. }
  S := 0;
  I := 0;
  repeat
    if I = 2 then
      Break;
    S := S + 1;
    I := I + 1;
  until I >= 10;
  if S <> 2 then
    Halt(5);

  { repeat + continue: умова перевіряється після continue. }
  S := 0;
  I := 0;
  repeat
    I := I + 1;
    if (I mod 2) = 0 then
      Continue;
    S := S + 1;
  until I >= 10;
  if S <> 5 then
    Halt(6);

  { Вкладені цикли: break виходить лише з внутрішнього. }
  S := 0;
  for I := 0 to 2 do
  begin
    for J := 0 to 9 do
    begin
      if J = 1 then
        Break;
      S := S + 1;
    end;
    S := S + 10;
  end;
  if S <> 33 then
    Halt(7);

  { break у внутрішньому while не чіпає зовнішній for. }
  S := 0;
  for I := 0 to 1 do
  begin
    J := 0;
    while J < 5 do
    begin
      if J = 2 then
        Break;
      S := S + 1;
      J := J + 1;
    end;
  end;
  if S <> 4 then
    Halt(8);

  Halt(41);
end.
