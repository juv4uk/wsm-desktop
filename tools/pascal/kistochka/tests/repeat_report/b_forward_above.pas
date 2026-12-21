{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Другий файл пари: forward-оголошення в слоті 1, виклик із тіла, що стоїть
  вище за тіло викликаного. Звіт компілює файли в одному процесі, тому слот
  ще тримає запис рівня 1 із a_nested_scope.pas. Виклик підпрограми
  верхнього рівня не має йти в гілку статичної ланки. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
program b_forward_above;

function Twice(N: LongInt): LongInt; forward;
function IsPart(N: LongInt): Boolean; forward;

function IsEven(N: LongInt): Boolean;
begin
  IsEven := IsPart(N);
end;

function Twice(N: LongInt): LongInt;
begin
  Twice := N * 2;
end;

function IsPart(N: LongInt): Boolean;
begin
  IsPart := (N and 1) = 0;
end;

begin
  if not IsEven(2) then Halt(1);
  if Twice(3) <> 6 then Halt(1);
  Halt(40);
end.
