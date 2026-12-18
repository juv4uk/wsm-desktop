{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ "Вишня на торт╕": коли сюрпризи запускаються, коли н╕, ╕ що вони лише малюють.
  --selftest запуска╓ перев╕рки; --shots ТЕКА (або стара позиц╕йна ТЕКА) пише PBM-зн╕мки. }
program vy_easter_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_region, vy_wm, vy_events, vy_cmd, vy_core, vy_scene, vy_layout,
  vy_settings, vy_out, vy_easter;

var
  Checks, Fails: LongInt;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Fails);
    WriteLn(#$EE#$E5' '#$F0#$F2#$EF#$EA#$FB#$EC#$EF': ', Name);
  end;
end;

function Same(const A, B: TFrame): Boolean;
var
  X, Y: LongInt;
begin
  for Y := 0 to A.Height - 1 do
    for X := 0 to A.Width - 1 do
      if FrameGetPhys(A, X, Y) <> FrameGetPhys(B, X, Y) then
        Exit(False);
  Result := True;
end;

var
  E: TEgg;
  Wm: TWm;
  Reg: TCmdRegistry;
  Damage: TRegion;
  F, Plain, Full: TFrame;
  I, Count: LongInt;
  Prefs, Back: TPrefs;
  Dir: string;

function ParseArgs: Boolean;
var
  ArgI: LongInt;
  Arg: string;
begin
  Result := False;
  Dir := '';
  ArgI := 1;
  while ArgI <= ParamCount do
  begin
    Arg := ParamStr(ArgI);
    if Arg = '--selftest' then
    begin
      { сум╕сн╕сть ╕з загальним запуском самотест╕в у CI }
    end
    else if Arg = '--shots' then
    begin
      Inc(ArgI);
      if ArgI > ParamCount then
      begin
        WriteLn(#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_easter_selftest [--selftest] [--shots '#$F4#$E5#$EB#$E1']');
        Exit;
      end;
      if Dir <> '' then
      begin
        WriteLn(#$D4#$C5#$CB#$D5' '#$C4#$CC#$D1' '#$DA#$CE#$A6#$CD#$CB#$A6#$D7' '#$DA#$C1#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6#$DE#$A6'');
        Exit;
      end;
      Dir := ParamStr(ArgI);
    end
    else if Copy(Arg, 1, 8) = '--shots=' then
    begin
      if Dir <> '' then
      begin
        WriteLn(#$D4#$C5#$CB#$D5' '#$C4#$CC#$D1' '#$DA#$CE#$A6#$CD#$CB#$A6#$D7' '#$DA#$C1#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6#$DE#$A6'');
        Exit;
      end;
      Dir := Copy(Arg, 9, MaxInt);
      if Dir = '' then
      begin
        WriteLn(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D4#$C5#$CB#$C1' '#$C4#$CC#$D1' '#$DA#$CE#$A6#$CD#$CB#$A6#$D7'');
        Exit;
      end;
    end
    else if (Arg <> '') and (Arg[1] = '-') then
    begin
      WriteLn(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4': ', Arg);
      WriteLn(#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_easter_selftest [--selftest] [--shots '#$F4#$E5#$EB#$E1']');
      Exit;
    end
    else if Dir = '' then
      Dir := Arg
    else
    begin
      WriteLn(#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7'; '#$D4#$C5#$CB#$D5' '#$C4#$CC#$D1' '#$DA#$CE#$A6#$CD#$CB#$A6#$D7' '#$DA#$C1#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6#$DE#$A6'');
      Exit;
    end;
    Inc(ArgI);
  end;
  if Dir <> '' then
  begin
    if not ForceDirectories(Dir) then
    begin
      WriteLn(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$D4#$C5#$CB#$D5' '#$C4#$CC#$D1' '#$DA#$CE#$A6#$CD#$CB#$A6#$D7': ', Dir);
      Exit;
    end;
    Dir := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  end;
  Result := True;
end;

procedure Click(X, Y: LongInt; NowMs: Int64);
begin
  WmEggWatch(Wm, MakeMouse(evMouseDown, X, Y), NowMs, Damage);
end;

procedure Shot(const Name: string; Kind, Frame, Years: LongInt; Garden: Boolean);
var
  Path, Err: string;
begin
  if Dir = '' then
    Exit;
  Wm.Egg.Kind := Kind;
  Wm.Egg.Frame := Frame;
  Wm.Egg.Years := Years;
  Wm.EggGarden := Garden;
  WmPaintAll(Wm, F);
  Path := IncludeTrailingPathDelimiter(Dir) + Name + '.pbm';
  if FileExists(Path) and not DeleteFile(Path) then
  begin
    Check(False, #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$C9#$C2#$D2#$C1#$D4#$C9' '#$D3#$D4#$C1#$D2#$C9#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' ' + Path);
    Exit;
  end;
  Err := WritePbm(F, Path);
  Check(Err = '', #$DA#$CE#$A6#$CD#$CF#$CB' ' + Name + ': ' + Err);
end;

begin
  Checks := 0;
  Fails := 0;
  if not ParseArgs then
    Halt(2);

  { с╕м клацань по вишн╕ }
  EggInit(E);
  for I := 1 to 6 do
    Check(not EggCherryClick(E, I * 200), #$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' ' + IntToStr(I) + ' '#$DD#$C5' '#$CE#$C5' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4'');
  Check(EggCherryClick(E, 1400), #$D3#$D8#$CF#$CD#$C5' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4'');
  Check(E.Kind = eeSprout, #$C3#$C5' '#$CB#$A6#$D3#$D4#$CF#$DE#$CB#$C1'');
  EggInit(E);
  for I := 1 to 6 do
    EggCherryClick(E, I * 200);
  Check(not EggCherryClick(E, 5000), #$C4#$CF#$D7#$C7#$C1' '#$D0#$C1#$D5#$DA#$C1' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$D3#$D0#$CF#$DE#$C1#$D4#$CB#$D5'');

  { абетка }
  EggInit(E);
  Count := 0;
  for I := 0 to AlphabetCount - 1 do
  begin
    Check(not EggType(E, ''), #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C2#$C9#$D7#$C1#$A4'');
    if EggType(E, EggLetter(I)) then
      Inc(Count);
  end;
  Check((Count = 1) and (E.Kind = eeLetters), #$D5#$D3#$D1' '#$C1#$C2#$C5#$D4#$CB#$C1' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4' '#$CC#$A6#$D4#$C5#$D2#$C9'');
  EggInit(E);
  for I := 0 to 5 do
    EggType(E, EggLetter(I));
  EggType(E, 'x');
  Check(E.AlphaPos = 0, #$DE#$D5#$D6#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1' '#$D3#$CB#$C9#$C4#$C1#$A4'');
  EggType(E, EggLetter(0));
  EggType(E, EggLetter(1));
  EggType(E, EggLetter(0));
  Check(E.AlphaPos = 1, '"'#$C1'" '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$CE#$C1#$C2#$CF#$D2#$D5' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$D3#$D0#$CF#$DE#$C1#$D4#$CB#$D5'');

  { дати }
  EggFirstRun := 0;
  EggSeenDay := 0;
  EggInit(E);
  Check(not EggDate(E, 1970, 4, 20), #$C4#$C1#$D7#$CE#$A6#$CA' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$CE#$A6#$DE#$CF#$C7#$CF'');
  Check((EggFirstRun = 0) and (E.Kind = eeNone), #$C4#$C1#$D7#$CE#$A6#$CA' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB' '#$CE#$C5' '#$DA#$C1#$D0#$C1#$CD''''#$D1#$D4#$CF#$D7#$D5#$A4#$D4#$D8#$D3#$D1'');
  Check(EggDate(E, 2027, 2, 1) and (EggFirstRun = 20270201) and (E.Kind = eeNone), #$D0#$C5#$D2#$DB#$C9#$CA' '#$DA#$C1#$D0#$D5#$D3#$CB'');
  Check(not EggDate(E, 2027, 2, 1), #$D5#$C4#$D2#$D5#$C7#$C5' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$D4#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF'');
  Check(EggDate(E, 2027, 4, 20) and (E.Kind = eeBlossom), #$D7#$C5#$D3#$CE#$CF#$C0' '#$C3#$D7#$A6#$D4#$C5'');
  EggInit(E);
  Check(not EggDate(E, 2027, 4, 20) and (E.Kind = eeNone), #$D4#$CF#$C7#$CF' '#$D6' '#$C4#$CE#$D1' '#$CE#$C5' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'');
  Check(EggDate(E, 2027, 4, 21) and (E.Kind = eeBlossom), #$CE#$C1#$D3#$D4#$D5#$D0#$CE#$CF#$C7#$CF' '#$C4#$CE#$D1' '#$DA#$CE#$CF#$D7#$D5'');
  EggInit(E);
  Check(EggDate(E, 2028, 2, 1) and (E.Kind = eeCake) and (E.Years = 1), #$D2#$A6#$DE#$CE#$C9#$C3#$D1': '#$D4#$CF#$D2#$D4'');
  Check(EggSeasonGarden(3, 9) and not EggSeasonGarden(3, 10), #$D3#$C1#$C4#$CF#$CB' '#$CC#$C9#$DB#$C5' 9 '#$C2#$C5#$D2#$C5#$DA#$CE#$D1'');
  Check(EggSeasonBlossom(4, 10) and EggSeasonBlossom(5, 10) and not EggSeasonBlossom(4, 9) and
    not EggSeasonBlossom(5, 11), #$CD#$C5#$D6#$A6' '#$C3#$D7#$A6#$D4#$A6#$CE#$CE#$D1'');

  { усе мина╓ саме }
  for Count := eeBlossom to eeCake do
  begin
    EggInit(E);
    E.Kind := Count;
    for I := 1 to EggLength(Count) do
      EggTick(E);
    Check((EggLength(Count) > 0) and (E.Kind = eeNone), #$D3#$C0#$D2#$D0#$D2#$C9#$DA' ' + IntToStr(Count) + ' '#$DA#$C1#$CB#$A6#$CE#$DE#$D5#$A4#$D4#$D8#$D3#$D1'');
  end;

  { в оболонц╕: вишня в стр╕чц╕, клав╕атура, малювання }
  FrameInit(F, 320, 200);
  FrameInit(Plain, 320, 200);
  FrameInit(Full, 320, 200);
  WmInit(Wm, 320, 200);
  RegInit(Reg);
  RegisterStandard(Reg);
  SetLength(Damage, 0);
  for I := 1 to 7 do
    Click(100, 3, I * 100);
  Check(Wm.Egg.Kind = eeNone, #$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$DA' '#$D7#$C9#$DB#$CE#$C0' '#$CE#$C5' '#$D2#$C1#$C8#$D5#$C0#$D4#$D8#$D3#$D1'');
  for I := 1 to 7 do
    CoreHandle(Wm, Reg, MakeMouse(evMouseDown, 5, 4), Damage);
  Check(Wm.Egg.Kind = eeSprout, #$D3#$A6#$CD' '#$CB#$CC#$C1#$C3#$C1#$CE#$D8' '#$D0#$CF' '#$D7#$C9#$DB#$CE#$A6' '#$CB#$D2#$A6#$DA#$D8' '#$D1#$C4#$D2#$CF' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'');
  Check(not Wm.MenuOpen, #$CD#$C5#$CE#$C0' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$CC#$CF#$D3#$D8'');

  WmInit(Wm, 320, 200);
  WmPaintAll(Wm, Plain);
  for I := eeBlossom to eeCake do
  begin
    Wm.Egg.Kind := I;
    Wm.Egg.Frame := 40;
    Wm.Egg.Years := 1;
    WmPaintAll(Wm, F);
    Check(not Same(F, Plain), #$D3#$C0#$D2#$D0#$D2#$C9#$DA' ' + IntToStr(I) + ' '#$D7#$C9#$C4#$CE#$CF'');
    WmPaintReference(Wm, Full);
    Check(Same(F, Full), #$D3#$C0#$D2#$D0#$D2#$C9#$DA' ' + IntToStr(I) + ' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CE#$C9#$CD' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1#$CD'');
  end;
  { п╕сля сюрпризу кадр той самий, що й був: лише малювання, жодних сл╕д╕в }
  Wm.Egg.Kind := eeCake;
  Wm.Egg.Frame := EggLength(eeCake) - 1;
  WmPaintAll(Wm, F);
  SetLength(Damage, 0);
  WmEggTick(Wm, Damage);
  WmPaint(Wm, F, Damage);
  Check((Wm.Egg.Kind = eeNone) and Same(F, Plain), #$D0#$A6#$D3#$CC#$D1' '#$CB#$A6#$CE#$C3#$D1' '#$CB#$C1#$C4#$D2' '#$DE#$C9#$D3#$D4#$C9#$CA'');
  Wm.EggGarden := True;
  WmPaintAll(Wm, F);
  Check(not Same(F, Plain), '9 '#$C2#$C5#$D2#$C5#$DA#$CE#$D1' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C1' '#$D3#$D4#$CF#$CC#$A6'');
  Wm.EggGarden := False;

  { налаштування пам'ятають перший запуск ╕ день сюрпризу }
  EggFirstRun := 20270201;
  EggSeenDay := 20270421;
  PrefsCollect(Prefs);
  Back := Prefs;
  Back.EggFirst := 0;
  Back.EggSeen := 0;
  Check(SettingsParse(SettingsSerialize(Prefs), Back) = '', #$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1'');
  Check((Back.EggFirst = 20270201) and (Back.EggSeen = 20270421), #$C4#$C1#$D4#$C9' '#$D0#$C5#$D2#$C5#$D6#$C9#$CC#$C9' '#$DA#$C1#$D0#$C9#$D3'');
  Check(SettingsParse('easter.seen='#$C1#$C2#$C9#$DD#$CF'', Back) = '', #$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$A4' '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$D8'');

  { зн╕мки для перегляду }
  WmInit(Wm, 320, 200);
  Shot('blossom', eeBlossom, 45, 0, False);
  Shot('sprout', eeSprout, 58, 0, False);
  Shot('letters', eeLetters, 60, 0, False);
  Shot('cake', eeCake, 60, 1, False);
  Shot('garden', eeNone, 0, 0, True);

  if Fails = 0 then
    WriteLn('vy_easter: '#$D5#$D3#$A6' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$DB#$CC#$C9'')
  else
  begin
    WriteLn('vy_easter: '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CC#$CF' ', Fails, ' '#$DA' ', Checks);
    Halt(1);
  end;
end.
