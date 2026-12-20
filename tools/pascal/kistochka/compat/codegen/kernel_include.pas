{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Директива включення: стала приходить ╕з файла .inc, а не з тексту програми.
  К╕сточка розгорта╓ включення в драйвер╕ до розбору, тож для не╖ це той
  самий текст, що й для FPC, ╕ код виходу мусить зб╕гатися. Саме ця форма
  стояла на завад╕ розбору kernel/src/wsm.entry.pas (44,5). }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_include;

const
  {$I kernel_include_data.inc}

var
  Sum: LongInt;
begin
  Sum := IncludedBase + IncludedStep;
  if Sum <> 42 then Halt(1);
  Halt(42);
end.
