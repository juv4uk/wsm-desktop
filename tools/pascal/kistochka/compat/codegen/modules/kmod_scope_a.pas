{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Два модулі можуть мати підпрограми з однаковими іменами: ім'я належить
  модулю, а не всьому образу. Тут `Mark` - власний, і `FromA` кличе саме
  його, хоч у kmod_scope_b є інший `Mark`. }
unit kmod_scope_a;

interface

function Mark: LongInt;
function FromA(N: LongInt): LongInt;

implementation

function Mark: LongInt;
begin
  Mark := 10;
end;

function FromA(N: LongInt): LongInt;
begin
  FromA := N + Mark;
end;

end.
