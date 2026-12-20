{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Самозбірка, крок 2: те саме ім'я підпрограми в різних модулях.
  Кісточка відмовляла з ceDuplicateName, бо таблиця імен була спільною
  на весь образ. Тепер ім'я належить модулю: власне видно першим, а
  неоднозначне - з останнього модуля в uses, як у FPC. }
program kernel_unit_scope;

uses kmod_scope_a, kmod_scope_b;

var
  S: LongInt;

begin
  S := FromA(1);      { 1 + 10 = 11: FromA бачить власний Mark з модуля a }
  S := S + Mark;      { 11 + 20 = 31: останній модуль у uses - b }
  Halt(S);            { 31 }
end.
