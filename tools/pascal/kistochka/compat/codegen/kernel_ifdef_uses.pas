{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ {$IFDEF UNIX} у uses. Лексер гасить директиву, а г╕лка лиша╓ться в
  потоц╕ - так само, як для {$IFDEF CPUX86_64}. К╕сточка й FPC мусять
  дати той самий код виходу.

  Саме ця форма стояла на завад╕ саморозбору власного kistochka.lpr:
  без не╖ К╕сточка в╕дмовляла на рядку 11 ще до розбору т╕ла. }
program kernel_ifdef_uses;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  {$IFDEF UNIX}kmod_counter,{$ENDIF}
  kmod_geometry;

var
  G: LongInt;
begin
  Total := 0;
  Bump(4);                    { Total := 0 + 2*4 + 3 = 11 }
  G := Twice(Total) + Step;   { 22 + 3 = 25 }
  if G <> 25 then Halt(1);
  { Модуль узято саме з-п╕д директиви, а не звичайним шляхом. }
  if Calls <> 1 then Halt(2);
end.
