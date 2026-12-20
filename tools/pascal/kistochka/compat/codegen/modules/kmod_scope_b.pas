{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Той самий `Mark`, що й у kmod_scope_a, але інше значення. Програма, яка
  вживає обидва модулі, бере ім'я з останнього в uses - як FPC. }
unit kmod_scope_b;

interface

function Mark: LongInt;

implementation

function Mark: LongInt;
begin
  Mark := 20;
end;

end.
