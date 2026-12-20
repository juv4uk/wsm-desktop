{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Найменший випадок `cdecl`: одна скалярна п╕дпрограма. Ран╕ше ця форма
  була в refuse_cdecl_routine - тепер К╕сточка ╖╖ прийма╓, а ф╕кстура
  зв╕ря╓ код виходу з FPC. }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}{$H-}
program kernel_cdecl_simple;

function Twice(X: LongInt): LongInt; cdecl;
begin
  Twice := X + X;
end;

begin
  Halt(Twice(2));
end.
