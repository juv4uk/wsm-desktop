{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Директива включення: стала приходить із файла .inc, а не з тексту програми.
  Кісточка розгортає включення в драйвері до розбору, тож для неї це той
  самий текст, що й для FPC, і код виходу мусить збігатися. Саме ця форма
  стояла на заваді розбору kernel/src/wsm.entry.pas (44,5). }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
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
