{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Самозб╕рка, крок 2: те саме ╕м'я п╕дпрограми в р╕зних модулях.
  К╕сточка в╕дмовляла з ceDuplicateName, бо таблиця ╕мен була сп╕льною
  на весь образ. Тепер ╕м'я належить модулю: власне видно першим, а
  неоднозначне - з останнього модуля в uses, як у FPC. }
program kernel_unit_scope;

uses kmod_scope_a, kmod_scope_b;

var
  S: LongInt;

begin
  S := FromA(1);      { 1 + 10 = 11: FromA бачить власний Mark з модуля a }
  S := S + Mark;      { 11 + 20 = 31: останн╕й модуль у uses - b }
  Halt(S);            { 31 }
end.
