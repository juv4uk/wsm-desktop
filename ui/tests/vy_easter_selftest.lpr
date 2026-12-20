{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ "Вишня на торт╕": коли сюрпризи запускаються, коли н╕, ╕ що вони лише малюють.
  --selftest запуска╓ перев╕рки; --shots ТЕКА (або стара позиц╕йна ТЕКА) пише PBM-зн╕мки. }
program vy_easter_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    WriteLn('НЕ ПРОЙШЛО: ', Name);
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
        WriteLn('використання: vy_easter_selftest [--selftest] [--shots ТЕКА]');
        Exit;
      end;
      if Dir <> '' then
      begin
        WriteLn('теку для зн╕мк╕в задано дв╕ч╕');
        Exit;
      end;
      Dir := ParamStr(ArgI);
    end
    else if Copy(Arg, 1, 8) = '--shots=' then
    begin
      if Dir <> '' then
      begin
        WriteLn('теку для зн╕мк╕в задано дв╕ч╕');
        Exit;
      end;
      Dir := Copy(Arg, 9, MaxInt);
      if Dir = '' then
      begin
        WriteLn('порожня тека для зн╕мк╕в');
        Exit;
      end;
    end
    else if (Arg <> '') and (Arg[1] = '-') then
    begin
      WriteLn('нев╕домий аргумент: ', Arg);
      WriteLn('використання: vy_easter_selftest [--selftest] [--shots ТЕКА]');
      Exit;
    end
    else if Dir = '' then
      Dir := Arg
    else
    begin
      WriteLn('забагато аргумент╕в; теку для зн╕мк╕в задано дв╕ч╕');
      Exit;
    end;
    Inc(ArgI);
  end;
  if Dir <> '' then
  begin
    if not ForceDirectories(Dir) then
    begin
      WriteLn('не вдалося створити теку для зн╕мк╕в: ', Dir);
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
    Check(False, 'не вдалося прибрати старий зн╕мок ' + Path);
    Exit;
  end;
  Err := WritePbm(F, Path);
  Check(Err = '', 'зн╕мок ' + Name + ': ' + Err);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Fails := 0;
  if not ParseArgs then
    Halt(2);

  { с╕м клацань по вишн╕ }
  EggInit(E);
  for I := 1 to 6 do
    Check(not EggCherryClick(E, I * 200), 'клацання ' + IntToStr(I) + ' ще не запуска╓');
  Check(EggCherryClick(E, 1400), 'сьоме запуска╓');
  Check(E.Kind = eeSprout, 'це к╕сточка');
  EggInit(E);
  for I := 1 to 6 do
    EggCherryClick(E, I * 200);
  Check(not EggCherryClick(E, 5000), 'довга пауза почина╓ спочатку');

  { абетка }
  EggInit(E);
  Count := 0;
  for I := 0 to AlphabetCount - 1 do
  begin
    Check(not EggType(E, ''), 'порожн╕й наб╕р не перебива╓');
    if EggType(E, EggLetter(I)) then
      Inc(Count);
  end;
  Check((Count = 1) and (E.Kind = eeLetters), 'уся абетка запуска╓ л╕тери');
  EggInit(E);
  for I := 0 to 5 do
    EggType(E, EggLetter(I));
  EggType(E, 'x');
  Check(E.AlphaPos = 0, 'чужа л╕тера скида╓');
  EggType(E, EggLetter(0));
  EggType(E, EggLetter(1));
  EggType(E, EggLetter(0));
  Check(E.AlphaPos = 1, '"а" посеред набору почина╓ спочатку');

  { дати }
  EggFirstRun := 0;
  EggSeenDay := 0;
  EggInit(E);
  Check(not EggDate(E, 1970, 4, 20), 'давн╕й годинник: н╕чого');
  Check((EggFirstRun = 0) and (E.Kind = eeNone), 'давн╕й годинник не запам''ятову╓ться');
  Check(EggDate(E, 2027, 2, 1) and (EggFirstRun = 20270201) and (E.Kind = eeNone), 'перший запуск');
  Check(not EggDate(E, 2027, 2, 1), 'удруге збер╕гати н╕чого');
  Check(EggDate(E, 2027, 4, 20) and (E.Kind = eeBlossom), 'весною цв╕те');
  EggInit(E);
  Check(not EggDate(E, 2027, 4, 20) and (E.Kind = eeNone), 'того ж дня не повторю╓ться');
  Check(EggDate(E, 2027, 4, 21) and (E.Kind = eeBlossom), 'наступного дня знову');
  EggInit(E);
  Check(EggDate(E, 2028, 2, 1) and (E.Kind = eeCake) and (E.Years = 1), 'р╕чниця: торт');
  Check(EggSeasonGarden(3, 9) and not EggSeasonGarden(3, 10), 'садок лише 9 березня');
  Check(EggSeasonBlossom(4, 10) and EggSeasonBlossom(5, 10) and not EggSeasonBlossom(4, 9) and
    not EggSeasonBlossom(5, 11), 'меж╕ цв╕т╕ння');

  { усе мина╓ саме }
  for Count := eeBlossom to eeCake do
  begin
    EggInit(E);
    E.Kind := Count;
    for I := 1 to EggLength(Count) do
      EggTick(E);
    Check((EggLength(Count) > 0) and (E.Kind = eeNone), 'сюрприз ' + IntToStr(Count) + ' зак╕нчу╓ться');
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
  Check(Wm.Egg.Kind = eeNone, 'клацання повз вишню не рахуються');
  for I := 1 to 7 do
    CoreHandle(Wm, Reg, MakeMouse(evMouseDown, 5, 4), Damage);
  Check(Wm.Egg.Kind = eeSprout, 'с╕м клацань по вишн╕ кр╕зь ядро оболонки');
  Check(not Wm.MenuOpen, 'меню не в╕дкрилось');

  WmInit(Wm, 320, 200);
  WmPaintAll(Wm, Plain);
  for I := eeBlossom to eeCake do
  begin
    Wm.Egg.Kind := I;
    Wm.Egg.Frame := 40;
    Wm.Egg.Years := 1;
    WmPaintAll(Wm, F);
    Check(not Same(F, Plain), 'сюрприз ' + IntToStr(I) + ' видно');
    WmPaintReference(Wm, Full);
    Check(Same(F, Full), 'сюрприз ' + IntToStr(I) + ' зб╕га╓ться з еталонним малюванням');
  end;
  { п╕сля сюрпризу кадр той самий, що й був: лише малювання, жодних сл╕д╕в }
  Wm.Egg.Kind := eeCake;
  Wm.Egg.Frame := EggLength(eeCake) - 1;
  WmPaintAll(Wm, F);
  SetLength(Damage, 0);
  WmEggTick(Wm, Damage);
  WmPaint(Wm, F, Damage);
  Check((Wm.Egg.Kind = eeNone) and Same(F, Plain), 'п╕сля к╕нця кадр чистий');
  Wm.EggGarden := True;
  WmPaintAll(Wm, F);
  Check(not Same(F, Plain), '9 березня рядок на стол╕');
  Wm.EggGarden := False;

  { налаштування пам'ятають перший запуск ╕ день сюрпризу }
  EggFirstRun := 20270201;
  EggSeenDay := 20270421;
  PrefsCollect(Prefs);
  Back := Prefs;
  Back.EggFirst := 0;
  Back.EggSeen := 0;
  Check(SettingsParse(SettingsSerialize(Prefs), Back) = '', 'налаштування читаються');
  Check((Back.EggFirst = 20270201) and (Back.EggSeen = 20270421), 'дати пережили запис');
  Check(SettingsParse('easter.seen=абищо', Back) = '', 'з╕псоване значення не лама╓ налаштувань');

  { зн╕мки для перегляду }
  WmInit(Wm, 320, 200);
  Shot('blossom', eeBlossom, 45, 0, False);
  Shot('sprout', eeSprout, 58, 0, False);
  Shot('letters', eeLetters, 60, 0, False);
  Shot('cake', eeCake, 60, 1, False);
  Shot('garden', eeNone, 0, 0, True);

  if Fails = 0 then
    WriteLn('vy_easter: ус╕ ', Checks, ' перев╕рок пройшли')
  else
  begin
    WriteLn('vy_easter: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
