{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест моделі лінз: яка лінза до якого об'єкта і чи вона лише читає. }
program vy_lens_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_lens;
var Failures: LongInt;
    S: TLensSubject;
    OkAll: Boolean;
    Plain, Filled: TLensInfo;
procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
procedure CheckS(const N, Got, Want: string);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': "', Got, '" <> "', Want, '"'); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;
  Check('пакет -> довіра', Ord(LensFor(lsPackage)), Ord(lkTrust));
  Check('пристрій -> залізо', Ord(LensFor(lsDevice)), Ord(lkHardware));
  Check('програма -> програма', Ord(LensFor(lsProgram)), Ord(lkProgram));
  Check('документ -> без лінзи', Ord(LensFor(lsDocument)), Ord(lkNone));
  Check('порожнє місце -> без лінзи', Ord(LensFor(lsNothing)), Ord(lkNone));
  Check('пакет показує', Ord(LensShows(lsPackage)), 1);
  Check('документ не показує', Ord(LensShows(lsDocument)), 0);

  { LensShows мусить узгоджуватись із LensFor для КОЖНОГО предмета:
    показ є, рівно коли є лінза. Інакше стіл покаже лінзу, якої нема,
    або сховає ту, що є. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
    if LensShows(S) <> (LensFor(S) <> lkNone) then
      OkAll := False;
  Check('показ збігається з наявністю лінзи', Ord(OkAll), 1);

  CheckS('підпис довіри', LensInfo(lsPackage).Title, 'довіра');
  CheckS('підпис заліза', LensInfo(lsDevice).Title, 'залізо');
  CheckS('без лінзи - без підпису', LensInfo(lsNothing).Title, '');
  Check('лінза лише читає (пакет)', Ord(LensInfo(lsPackage).ReadOnly), 1);
  Check('лінза лише читає (пристрій)', Ord(LensInfo(lsDevice).ReadOnly), 1);
  { Лінза зі значенням від джерела даних. }
  CheckS('пакет: значення передано', LensWithValue(lsPackage, 'довірено').Value, 'довірено');
  CheckS('пакет: підпис лишився', LensWithValue(lsPackage, 'довірено').Title, 'довіра');
  CheckS('порожнє значення не стає "гаразд"', LensWithValue(lsPackage, '').Value, '');

  { LensWithValue лише вписує значення. Вид, підпис і "лише читає"
    мусять лишитися тими самими для КОЖНОГО предмета - інакше підпис
    під лінзою розійдеться з тим, що вона насправді показує. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
  begin
    Plain := LensInfo(S);
    Filled := LensWithValue(S, 'перевірка');
    if (Filled.Kind <> Plain.Kind) or
       (Filled.Title <> Plain.Title) or
       (Filled.ReadOnly <> Plain.ReadOnly) then
      OkAll := False;
    if Filled.Value <> 'перевірка' then
      OkAll := False;
  end;
  Check('значення не змінює вид, підпис і ReadOnly', Ord(OkAll), 1);

  CheckS('документ: значення не потрібне', LensWithValue(lsDocument, 'x').Value, 'x');
  Check('документ: лінзи все одно немає', Ord(LensWithValue(lsDocument, 'x').Kind), Ord(lkNone));
  Check('лінза зі значенням лише читає', Ord(LensWithValue(lsDevice, 'b350').ReadOnly), 1);

  if Failures > 0 then begin WriteLn('збоїв: ', Failures); Halt(1); end;
  WriteLn('vy_lens: усі перевірки пройдено');
  { Машинний маркер латиницею: воркфлоу лишається UTF-8, а вивід
    програми - KOI8-U, тому grep за українським рядком не збігається. }
  WriteLn('vy_lens: SELFTEST-PASS');
end.
