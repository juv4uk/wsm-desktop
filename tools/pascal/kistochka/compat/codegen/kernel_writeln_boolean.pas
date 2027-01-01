{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Write/WriteLn над Boolean друкують TRUE або FALSE, як FPC, а не 1/0.
  Перевіряються всі шляхи: змінна, літерал, порівняння, результат функції
  й кілька аргументів разом. tests/codegen.sh звіряє і вивід, і код виходу. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_writeln_boolean;

var
  Flag, Other: Boolean;

function IsBig(Value: LongInt): Boolean;
begin
  IsBig := Value > 10;
end;

begin
  Flag := True;
  Other := False;
  WriteLn(Flag);
  WriteLn(Other);
  WriteLn(True);
  WriteLn(False);
  WriteLn(3 > 2);
  WriteLn(2 > 3);
  WriteLn(IsBig(11));
  WriteLn(IsBig(10));
  Write(Flag);
  Write(' ');
  Write(Other);
  WriteLn;
  WriteLn('flag=', Flag, ' other=', Other);
  if Flag and not Other then
    WriteLn('AND-OK');
end.
