{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_fpc_result_without_switch;

{$mode fpc}{$CODEPAGE UTF8}{$H+}

{ У чистому ⟨$mode fpc⟩ немає неявного імені `Result`.
  Результат задається ім'ям функції; цей файл навмисно порушує правило. }

function SumTo(N: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to N do
    Result := Result + I;
end;

begin
  WriteLn(SumTo(3));
end.
