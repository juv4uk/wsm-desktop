{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест модел╕ л╕нз: яка л╕нза до якого об'╓кта ╕ чи вона лише чита╓. }
program vy_lens_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_lens;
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  Check('пакет -> дов╕ра', Ord(LensFor(lsPackage)), Ord(lkTrust));
  Check('пристр╕й -> зал╕зо', Ord(LensFor(lsDevice)), Ord(lkHardware));
  Check('програма -> програма', Ord(LensFor(lsProgram)), Ord(lkProgram));
  Check('документ -> без л╕нзи', Ord(LensFor(lsDocument)), Ord(lkNone));
  Check('порожн╓ м╕сце -> без л╕нзи', Ord(LensFor(lsNothing)), Ord(lkNone));
  Check('пакет показу╓', Ord(LensShows(lsPackage)), 1);
  Check('документ не показу╓', Ord(LensShows(lsDocument)), 0);

  { LensShows мусить узгоджуватись ╕з LensFor для КОЖНОГО предмета:
    показ ╓, р╕вно коли ╓ л╕нза. ╤накше ст╕л покаже л╕нзу, яко╖ нема,
    або схова╓ ту, що ╓. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
    if LensShows(S) <> (LensFor(S) <> lkNone) then
      OkAll := False;
  Check('показ зб╕га╓ться з наявн╕стю л╕нзи', Ord(OkAll), 1);

  CheckS('п╕дпис дов╕ри', LensInfo(lsPackage).Title, 'дов╕ра');
  CheckS('п╕дпис зал╕за', LensInfo(lsDevice).Title, 'зал╕зо');
  CheckS('без л╕нзи - без п╕дпису', LensInfo(lsNothing).Title, '');
  Check('л╕нза лише чита╓ (пакет)', Ord(LensInfo(lsPackage).ReadOnly), 1);
  Check('л╕нза лише чита╓ (пристр╕й)', Ord(LensInfo(lsDevice).ReadOnly), 1);
  { Л╕нза з╕ значенням в╕д джерела даних. }
  CheckS('пакет: значення передано', LensWithValue(lsPackage, 'дов╕рено').Value, 'дов╕рено');
  CheckS('пакет: п╕дпис лишився', LensWithValue(lsPackage, 'дов╕рено').Title, 'дов╕ра');
  CheckS('порожн╓ значення не ста╓ "гаразд"', LensWithValue(lsPackage, '').Value, '');

  { LensWithValue лише впису╓ значення. Вид, п╕дпис ╕ "лише чита╓"
    мусять лишитися тими самими для КОЖНОГО предмета - ╕накше п╕дпис
    п╕д л╕нзою роз╕йдеться з тим, що вона насправд╕ показу╓. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
  begin
    Plain := LensInfo(S);
    Filled := LensWithValue(S, 'перев╕рка');
    if (Filled.Kind <> Plain.Kind) or
       (Filled.Title <> Plain.Title) or
       (Filled.ReadOnly <> Plain.ReadOnly) then
      OkAll := False;
    if Filled.Value <> 'перев╕рка' then
      OkAll := False;
  end;
  Check('значення не зм╕ню╓ вид, п╕дпис ╕ ReadOnly', Ord(OkAll), 1);

  CheckS('документ: значення не потр╕бне', LensWithValue(lsDocument, 'x').Value, 'x');
  Check('документ: л╕нзи все одно нема╓', Ord(LensWithValue(lsDocument, 'x').Kind), Ord(lkNone));
  Check('л╕нза з╕ значенням лише чита╓', Ord(LensWithValue(lsDevice, 'b350').ReadOnly), 1);

  if Failures > 0 then begin WriteLn('збо╖в: ', Failures); Halt(1); end;
  WriteLn('vy_lens: ус╕ перев╕рки пройдено');
  { Машинний маркер латиницею: воркфлоу лиша╓ться UTF-8, а вив╕д
    програми - KOI8-U, тому grep за укра╖нським рядком не зб╕га╓ться. }
  WriteLn('vy_lens: SELFTEST-PASS');
end.
