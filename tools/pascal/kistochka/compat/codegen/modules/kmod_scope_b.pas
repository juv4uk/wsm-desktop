{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$codepage 21866}
{ Той самий `Mark`, що й у kmod_scope_a, але ╕нше значення. Програма, яка
  вжива╓ обидва модул╕, бере ╕м'я з останнього в uses - як FPC. }
unit kmod_scope_b;

interface

function Mark: LongInt;

implementation

function Mark: LongInt;
begin
  Mark := 20;
end;

end.
