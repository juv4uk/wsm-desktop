{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_out_name;
{ out - модифікатор параметра й водночас звичайне ім'я, як у vy_region.
  Глобальну Out оголошено після Give: інакше FPC сам перестає бачити
  модифікатор. }

procedure Give(out V: LongInt);
begin
  V := 40;
end;

procedure Twice(var Out: LongInt);
begin
  Out := Out * 2;
end;

var
  Out: LongInt;

begin
  Give(Out);
  Twice(Out);
  if Out > 0 then
    Out := Out + 1;
  Halt(Out);
end.
