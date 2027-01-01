{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виклик процедурного поля через вказівник: C^.Notify(...) і C^.Probe(...).
  Так wsm_pci_mech1.pas кличе C^.WritePort32, C^.ReadPort32 і
  C^.LeaveCritical; парсер у позиції оператора дає ланцюжок імен без вузла
  поля, тож генератор має сам розіменувати вказівник і взяти поле. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_pointer_field_proc_call;

type
  TNotify = procedure(Context: Pointer; N: LongInt); cdecl;
  TProbe = function(Context: Pointer; Port: Word): LongWord; cdecl;
  TContext = record
    Base: LongInt;
    Notify: TNotify;
    Probe: TProbe;
  end;
  PContext = ^TContext;

var
  Total: LongInt;
  Ctx: TContext;

procedure AddNotify(Context: Pointer; N: LongInt); cdecl;
begin
  Total := Total + PContext(Context)^.Base + N;
end;

function DoubleProbe(Context: Pointer; Port: Word): LongWord; cdecl;
begin
  DoubleProbe := PContext(Context)^.Base * 2 + Port;
end;

procedure Run(C: PContext);
begin
  C^.Notify(C, 3);
  Total := Total + C^.Probe(C, 7);
end;

begin
  Ctx.Base := 10;
  Ctx.Notify := @AddNotify;
  Ctx.Probe := @DoubleProbe;
  Total := 0;
  Run(@Ctx);
  WriteLn('total=', Total);
end.
