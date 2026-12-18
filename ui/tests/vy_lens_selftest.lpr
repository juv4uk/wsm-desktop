{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест модел╕ л╕нз: яка л╕нза до якого об'╓кта ╕ чи вона лише чита╓. }
program vy_lens_selftest;
{$mode objfpc}{$H+}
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
  Failures := 0;
  Check(#$D0#$C1#$CB#$C5#$D4' -> '#$C4#$CF#$D7#$A6#$D2#$C1'', Ord(LensFor(lsPackage)), Ord(lkTrust));
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' -> '#$DA#$C1#$CC#$A6#$DA#$CF'', Ord(LensFor(lsDevice)), Ord(lkHardware));
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' -> '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'', Ord(LensFor(lsProgram)), Ord(lkProgram));
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' -> '#$C2#$C5#$DA' '#$CC#$A6#$CE#$DA#$C9'', Ord(LensFor(lsDocument)), Ord(lkNone));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$A6#$D3#$C3#$C5' -> '#$C2#$C5#$DA' '#$CC#$A6#$CE#$DA#$C9'', Ord(LensFor(lsNothing)), Ord(lkNone));
  Check(#$D0#$C1#$CB#$C5#$D4' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4'', Ord(LensShows(lsPackage)), 1);
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4'', Ord(LensShows(lsDocument)), 0);

  { LensShows мусить узгоджуватись ╕з LensFor для КОЖНОГО предмета:
    показ ╓, р╕вно коли ╓ л╕нза. ╤накше ст╕л покаже л╕нзу, яко╖ нема,
    або схова╓ ту, що ╓. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
    if LensShows(S) <> (LensFor(S) <> lkNone) then
      OkAll := False;
  Check(#$D0#$CF#$CB#$C1#$DA' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CE#$C1#$D1#$D7#$CE#$A6#$D3#$D4#$C0' '#$CC#$A6#$CE#$DA#$C9'', Ord(OkAll), 1);

  CheckS(#$D0#$A6#$C4#$D0#$C9#$D3' '#$C4#$CF#$D7#$A6#$D2#$C9'', LensInfo(lsPackage).Title, #$C4#$CF#$D7#$A6#$D2#$C1'');
  CheckS(#$D0#$A6#$C4#$D0#$C9#$D3' '#$DA#$C1#$CC#$A6#$DA#$C1'', LensInfo(lsDevice).Title, #$DA#$C1#$CC#$A6#$DA#$CF'');
  CheckS(#$C2#$C5#$DA' '#$CC#$A6#$CE#$DA#$C9' - '#$C2#$C5#$DA' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5'', LensInfo(lsNothing).Title, '');
  Check(#$CC#$A6#$CE#$DA#$C1' '#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$A4' ('#$D0#$C1#$CB#$C5#$D4')', Ord(LensInfo(lsPackage).ReadOnly), 1);
  Check(#$CC#$A6#$CE#$DA#$C1' '#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$A4' ('#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA')', Ord(LensInfo(lsDevice).ReadOnly), 1);
  { Л╕нза з╕ значенням в╕д джерела даних. }
  CheckS(#$D0#$C1#$CB#$C5#$D4': '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'', LensWithValue(lsPackage, #$C4#$CF#$D7#$A6#$D2#$C5#$CE#$CF'').Value, #$C4#$CF#$D7#$A6#$D2#$C5#$CE#$CF'');
  CheckS(#$D0#$C1#$CB#$C5#$D4': '#$D0#$A6#$C4#$D0#$C9#$D3' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1'', LensWithValue(lsPackage, #$C4#$CF#$D7#$A6#$D2#$C5#$CE#$CF'').Title, #$C4#$CF#$D7#$A6#$D2#$C1'');
  CheckS(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D3#$D4#$C1#$A4' "'#$C7#$C1#$D2#$C1#$DA#$C4'"', LensWithValue(lsPackage, '').Value, '');

  { LensWithValue лише впису╓ значення. Вид, п╕дпис ╕ "лише чита╓"
    мусять лишитися тими самими для КОЖНОГО предмета - ╕накше п╕дпис
    п╕д л╕нзою роз╕йдеться з тим, що вона насправд╕ показу╓. }
  OkAll := True;
  for S := Low(TLensSubject) to High(TLensSubject) do
  begin
    Plain := LensInfo(S);
    Filled := LensWithValue(S, #$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
    if (Filled.Kind <> Plain.Kind) or
       (Filled.Title <> Plain.Title) or
       (Filled.ReadOnly <> Plain.ReadOnly) then
      OkAll := False;
    if Filled.Value <> #$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'' then
      OkAll := False;
  end;
  Check(#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D7#$C9#$C4', '#$D0#$A6#$C4#$D0#$C9#$D3' '#$A6' ReadOnly', Ord(OkAll), 1);

  CheckS(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4': '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C5'', LensWithValue(lsDocument, 'x').Value, 'x');
  Check(#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4': '#$CC#$A6#$CE#$DA#$C9' '#$D7#$D3#$C5' '#$CF#$C4#$CE#$CF' '#$CE#$C5#$CD#$C1#$A4'', Ord(LensWithValue(lsDocument, 'x').Kind), Ord(lkNone));
  Check(#$CC#$A6#$CE#$DA#$C1' '#$DA#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1#$CD' '#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$A4'', Ord(LensWithValue(lsDevice, 'b350').ReadOnly), 1);

  if Failures > 0 then begin WriteLn(#$DA#$C2#$CF#$A7#$D7': ', Failures); Halt(1); end;
  WriteLn('vy_lens: '#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
end.
