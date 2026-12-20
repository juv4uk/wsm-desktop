{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Мнемон╕ка `rdtsc` в asm-п╕дмножин╕: молодш╕ 32 б╕ти л╕чильника такт╕в.
  Два читання посп╕ль дають р╕зницю за модулем 2^32, тож переповнення
  молодших б╕т не спотворю╓ порядок. Той самий код виходу, що у FPC.
  Саме цю конструкц╕ю бере kistochka_ast_selftest.pas для зам╕ру. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}{$asmmode intel}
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
