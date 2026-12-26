{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль у ⟨$mode fpc⟩ з директивою ⟨$modeswitch result⟩.

  У FPC ім'я `Result` у ⟨$mode fpc⟩ не визначене, доки модуль не ввімкне
  `⟨$modeswitch result⟩`. Кісточка директиву приймала лексером, але в
  codegen `Result` дозволявся лише поза fpc-режимом: тоді цей модуль
  відмовляв "невідоме ім'я". Тепер директива в тексті модуля повертає
  `Result`, як у FPC. }
unit kmod_result_switch;

{$mode fpc}{$CODEPAGE UTF8}{$H+}{$modeswitch result}

interface

function KmodSumTo(N: LongInt): LongInt;
function KmodDoublings(N: LongInt): LongInt;

implementation

function KmodSumTo(N: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to N do
    Result := Result + I;
end;

function KmodDoublings(N: LongInt): LongInt;
begin
  Result := 1;
  while N > 1 do
  begin
    Result := Result * 2;
    Dec(N);
  end;
end;

end.
