{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Result` у ⟨$mode fpc⟩ з директивою `⟨$modeswitch result⟩`.

  У FPC `Result` - ім'я результату функції в ObjFPC/Delphi режимах; у
  ⟨$mode fpc⟩ його немає, доки модуль не ввімкне `⟨$modeswitch result⟩`.
  Кісточка директиву приймала (лексер), але codegen дивився лише на
  наявність `⟨$mode fpc⟩` у тексті й відмовляв `Result` "невідоме ім'я".
  Тепер директива в тексті модуля повертає `Result`, а без неї fpc-режим
  і далі відмовляє - як FPC (фікстура `refuse_fpc_result_without_switch`).

  Що перевіряється:

  - присвоєння `Result` і читання його ж у виразі (`Result := Result + I`);
  - `Result` у виклику іншої функції та як аргумент;
  - ім'я самої функції поруч із `Result` (FPC дозволяє обидва);
  - `Result` у модулі з `⟨$modeswitch result⟩` (kmod_result_switch).

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять
  дати те саме. }
program kernel_fpc_modeswitch_result;

{$mode fpc}{$CODEPAGE UTF8}{$H+}{$modeswitch result}

uses
  kmod_result_switch;

function SumTo(N: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to N do
    Result := Result + I;
end;

function Twice(N: LongInt): LongInt;
begin
  Result := SumTo(N) * 2;
end;

{ Ім'я функції як результат - теж працює поруч із Result. }
function ByName(N: LongInt): LongInt;
begin
  ByName := N + 1;
end;

function Mixed(N: LongInt): LongInt;
begin
  Result := ByName(N);
  Result := Result + SumTo(N);
end;

function Countdown(N: LongInt): LongInt;
begin
  Result := 0;
  repeat
    Result := Result + N;
    Dec(N);
  until N <= 0;
end;

begin
  if SumTo(10) <> 55 then Halt(1);
  if Twice(10) <> 110 then Halt(2);
  if ByName(4) <> 5 then Halt(3);
  if Mixed(4) <> 5 + 10 then Halt(4);
  if Countdown(4) <> 10 then Halt(5);
  if KmodSumTo(10) <> 55 then Halt(6);
  if KmodDoublings(5) <> 16 then Halt(7);

  WriteLn(SumTo(10), ' ', Twice(10), ' ', ByName(4), ' ', Mixed(4));
  WriteLn(Countdown(4), ' ', KmodSumTo(10), ' ', KmodDoublings(5));
  Halt(12);
end.
