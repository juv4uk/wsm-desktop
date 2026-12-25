{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_fpc_result_without_switch;

{$mode fpc}{$CODEPAGE UTF8}{$H+}

{ ⟨$mode fpc⟩ без директиви modeswitch result: імені `Result` немає.

  У FPC `Result` є в ObjFPC/Delphi режимах, а в fpc-режимі його не
  визначено, доки модуль не ввімкне modeswitch result. Кісточка мусить
  відмовляти так само: інакше вона приймала б програму, яку FPC не збирає.
  Дзеркало фікстури `kernel_fpc_modeswitch_result`, де директива є.

  Директива режиму стоїть одразу під заголовком, а не за довгим описом:
  Кісточка шукає ⟨$mode fpc⟩ у перших 256 байтах тексту (SourceUsesFpcMode),
  тож коментар перед нею вивів би файл із fpc-режиму. }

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
