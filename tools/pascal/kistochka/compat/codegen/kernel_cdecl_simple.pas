{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Найменший випадок `cdecl`: одна скалярна підпрограма. Раніше ця форма
  була в refuse_cdecl_routine - тепер Кісточка її приймає, а фікстура
  звіряє код виходу з FPC. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_cdecl_simple;

function Twice(X: LongInt): LongInt; cdecl;
begin
  Twice := X + X;
end;

begin
  Halt(Twice(2));
end.
