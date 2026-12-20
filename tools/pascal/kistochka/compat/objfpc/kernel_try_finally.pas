{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозб╕рка, ст╕на "try ... finally": kistochka_kernel_report.pas трима╓
  TStringList у try/finally, ╕ через це К╕сточка не розбирала власний
  модуль зв╕ту. Винятк╕в у п╕дмножин╕ нема╓, тож "нарешт╕" - це проста
  посл╕довн╕сть п╕сля т╕ла; код виходу мусить зб╕гтися з FPC. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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
