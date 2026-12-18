{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Запуск секцій initialization усіх модулів у вільностоячому ядрі (без цього рядки,
  динамічні масиви й класи «Вишні» не працюють) і два символи, яких вимагає system.
}
unit wsm.runtime;

{$mode objfpc}{$J-}
{$asmmode intel}

interface

procedure WsmRuntimeInit;

implementation

uses
  wsm.serial,
  wsm.rtlboot;

var
  { Ці два імені вимагає system із embedded RTL. }
  StackTopMark: Pointer; export name '_stack_top';

{ Сюди веде будь-яка помилка часу виконання: кажемо код і місце, а не мовчимо. }
{ Сюди веде будь-яка помилка часу виконання: кажемо код і місце, а не мовчимо. }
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
  if not WsmRtlBootKoi8USelfTest then
  begin
    Say('WSM-RT KOI8-U RTL=FAIL'#10);
    Halt(1);
  end;
  Say('WSM-RT KOI8-U RTL=PASS'#10);
end;

end.
