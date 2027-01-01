{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Мнемоніка `rdtsc` в asm-підмножині: молодші 32 біти лічильника тактів.
  Два читання поспіль дають різницю за модулем 2^32, тож переповнення
  молодших біт не спотворює порядок. Той самий код виходу, що у FPC.
  Саме цю конструкцію бере kistochka_ast_selftest.pas для заміру. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$asmmode intel}
program kernel_asm_rdtsc;

function Ticks: LongWord; assembler; nostackframe;
asm
  rdtsc
  ret
end;

var
  First, Second, Delta: LongWord;

begin
  First := Ticks;
  Second := Ticks;
  Delta := Second - First;
  if Delta < $80000000 then
    WriteLn('ticks_ordered=1')
  else
    WriteLn('ticks_ordered=0');
end.
