{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ELSE, IFNDEF ╕ невизначений символ в умовн╕й комп╕ляц╕╖.
  Дос╕ лексер гасив директиву й лишав у потоц╕ ОБИДВ╤ г╕лки, а ELSE був
  забороненою директивою: програма з ELSE не збиралась узагал╕. Тепер
  г╕лку, яко╖ не взято, перестрибують, ╕ в AST вона не потрапля╓.

  Символи вибрано так, щоб FPC ╕ К╕сточка бачили однакову картину:
  CPUX86_64 визначений в обох, WSM_FIXTURE_UNDEFINED - н╕ в кого. Тому
  кожен крок мусить дати той самий код виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_ifdef_else;

var
  Code: LongInt;

begin
  Code := 0;

  { визначений символ: узято г╕лку IFDEF, г╕лка ELSE перестрибнута }
  {$IFDEF CPUX86_64}
  Code := Code + 1;
  {$ELSE}
  Code := Code + 64;
  {$ENDIF}
  if Code <> 1 then Halt(1);

  { невизначений символ: узято г╕лку ELSE }
  {$IFDEF WSM_FIXTURE_UNDEFINED}
  Code := Code + 128;
  {$ELSE}
  Code := Code + 2;
  {$ENDIF}
  if Code <> 3 then Halt(2);

  { IFNDEF на визначеному символ╕ теж веде в ELSE }
  {$IFNDEF CPUX86_64}
  Code := Code + 256;
  {$ELSE}
  Code := Code + 4;
  {$ENDIF}
  if Code <> 7 then Halt(3);

  { вкладен╕сть: внутр╕шн╕й р╕вень у пропущен╕й г╕лц╕ не ма╓ лишити сл╕ду }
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

  { IFNDEF на невизначеному символ╕: г╕лка взята, ELSE перестрибнутий }
  {$IFNDEF WSM_FIXTURE_UNDEFINED}
  Code := Code + 16;
  {$ELSE}
  Code := Code + 2048;
  {$ENDIF}
  if Code <> 31 then Halt(5);

  Halt(0);
end.
