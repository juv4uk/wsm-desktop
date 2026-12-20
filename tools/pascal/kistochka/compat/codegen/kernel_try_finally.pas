{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозбірка, стіна "try ... finally": kistochka_kernel_report.pas тримає
  TStringList у try/finally, і через це Кісточка не розбирала власний
  модуль звіту. Винятків у підмножині немає, тож "нарешті" - це проста
  послідовність після тіла; код виходу мусить збігтися з FPC. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_try_finally;

var
  Total: LongInt;

procedure Add(N: LongInt);
begin
  try
    Total := Total + N;
  finally
    Total := Total + 1;
  end;
end;

begin
  Total := 0;
  Add(4);                       { 4 + 1 = 5 }
  try
    Total := Total * 3;         { 15 }
    try
      Total := Total + 5;       { 20 }
    finally
      Total := Total + 2;       { 22 }
    end;
  finally
    Total := Total + 8;         { 30 }
  end;
  Halt(Total);
end.
