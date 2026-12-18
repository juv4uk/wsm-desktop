{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Запуск секц╕й initialization ус╕х модул╕в у в╕льностоячому ядр╕ (без цього рядки,
  динам╕чн╕ масиви й класи ~Вишн╕~ не працюють) ╕ два символи, яких вимага╓ system.
}
unit wsm.runtime;

{$mode objfpc}{$J-}
{$codepage 21866}
{$asmmode intel}

interface

procedure WsmRuntimeInit;

implementation

uses
  wsm.serial;

var
  { Ц╕ два ╕мен╕ вимага╓ system ╕з embedded RTL. }
  StackTopMark: Pointer; export name '_stack_top';

{ Сюди веде будь-яка помилка часу виконання: кажемо код ╕ м╕сце, а не мовчимо. }
{ Сюди веде будь-яка помилка часу виконання: кажемо код ╕ м╕сце, а не мовчимо. }
procedure HaltProc; [public, alias: '_haltproc'];
begin
  Say('WSM-RT HALT code=');
  SayDec(ExitCode);
  Say(' addr=');
  SayDec(Int64(PtrUInt(ErrorAddr)));
  Say(#10);
  asm
    cli
  @again:
    hlt
    jmp @again
  end;
end;

procedure InitUnits; external name 'FPC_INITIALIZEUNITS';

procedure WsmRuntimeInit;
begin
  InitUnits;
end;

end.
