{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ {$IFDEF UNIX} у uses. Лексер гасить директиву, а гілка лишається в
  потоці - так само, як для {$IFDEF CPUX86_64}. Кісточка й FPC мусять
  дати той самий код виходу.

  Саме ця форма стояла на заваді саморозбору власного kistochka.lpr:
  без неї Кісточка відмовляла на рядку 11 ще до розбору тіла. }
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
  { Модуль узято саме з-під директиви, а не звичайним шляхом. }
  if Calls <> 1 then Halt(2);
end.
