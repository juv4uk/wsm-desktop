{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ELSE, IFNDEF і невизначений символ в умовній компіляції.
  Досі лексер гасив директиву й лишав у потоці ОБИДВІ гілки, а ELSE був
  забороненою директивою: програма з ELSE не збиралась узагалі. Тепер
  гілку, якої не взято, перестрибують, і в AST вона не потрапляє.

  Символи вибрано так, щоб FPC і Кісточка бачили однакову картину:
  CPUX86_64 визначений в обох, WSM_FIXTURE_UNDEFINED - ні в кого. Тому
  кожен крок мусить дати той самий код виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_ifdef_else;

var
  Code: LongInt;

begin
  Code := 0;

  { визначений символ: узято гілку IFDEF, гілка ELSE перестрибнута }
  {$IFDEF CPUX86_64}
  Code := Code + 1;
  {$ELSE}
  Code := Code + 64;
  {$ENDIF}
  if Code <> 1 then Halt(1);

  { невизначений символ: узято гілку ELSE }
  {$IFDEF WSM_FIXTURE_UNDEFINED}
  Code := Code + 128;
  {$ELSE}
  Code := Code + 2;
  {$ENDIF}
  if Code <> 3 then Halt(2);

  { IFNDEF на визначеному символі теж веде в ELSE }
  {$IFNDEF CPUX86_64}
  Code := Code + 256;
  {$ELSE}
  Code := Code + 4;
  {$ENDIF}
  if Code <> 7 then Halt(3);

  { вкладеність: внутрішній рівень у пропущеній гілці не має лишити сліду }
  {$IFDEF WSM_FIXTURE_UNDEFINED}
    {$IFDEF CPUX86_64}
    Code := Code + 512;
    {$ENDIF}
  {$ELSE}
    {$IFDEF CPUX86_64}
    Code := Code + 8;
    {$ELSE}
    Code := Code + 1024;
    {$ENDIF}
  {$ENDIF}
  if Code <> 15 then Halt(4);

  { IFNDEF на невизначеному символі: гілка взята, ELSE перестрибнутий }
  {$IFNDEF WSM_FIXTURE_UNDEFINED}
  Code := Code + 16;
  {$ELSE}
  Code := Code + 2048;
  {$ENDIF}
  if Code <> 31 then Halt(5);

  Halt(0);
end.
