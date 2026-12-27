{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ "Вишня на торті": коли сюрпризи запускаються, коли ні, і що вони лише малюють.
  --selftest запускає перевірки; --shots ТЕКА (або стара позиційна ТЕКА) пише PBM-знімки. }
program vy_easter_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_region, vy_events, vy_cmd, vy_core, vy_scene, vy_layout,
  vy_settings, vy_out, vy_easter, vy_wm_paint, vy_wm_core;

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
        begin Same := False; Exit; end;
  Same := True;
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
const UpperAlphabet: UTF8String = 'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ';

function ParseArgs: Boolean;
var
  ArgI: LongInt;
  Arg: string;
begin
  ParseArgs := False;
  Dir := '';
  ArgI := 1;
  while ArgI <= ParamCount do
  begin
    Arg := ParamStr(ArgI);
    if Arg = '--selftest' then
    begin
      { сумісність із загальним запуском самотестів у CI }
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
        WriteLn('теку для знімків задано двічі');
        Exit;
      end;
      Dir := ParamStr(ArgI);
    end
    else if Copy(Arg, 1, 8) = '--shots=' then
    begin
      if Dir <> '' then
      begin
        WriteLn('теку для знімків задано двічі');
        Exit;
      end;
      Dir := Copy(Arg, 9, MaxInt);
      if Dir = '' then
      begin
        WriteLn('порожня тека для знімків');
        Exit;
      end;
    end
    else if (Arg <> '') and (Arg[1] = '-') then
    begin
      WriteLn('невідомий аргумент: ', Arg);
      WriteLn('використання: vy_easter_selftest [--selftest] [--shots ТЕКА]');
      Exit;
    end
    else if Dir = '' then
      Dir := Arg
    else
    begin
      WriteLn('забагато аргументів; теку для знімків задано двічі');
      Exit;
    end;
    Inc(ArgI);
  end;
  if Dir <> '' then
  begin
    if not ForceDirectories(Dir) then
    begin
      WriteLn('не вдалося створити теку для знімків: ', Dir);
      Exit;
    end;
    Dir := ExcludeTrailingPathDelimiter(ExpandFileName(Dir));
  end;
  ParseArgs := True;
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
    Check(False, 'не вдалося прибрати старий знімок ' + Path);
    Exit;
  end;
  Err := WritePbm(F, Path);
  Check(Err = '', 'знімок ' + Name + ': ' + Err);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Fails := 0;
  if not ParseArgs then
    Halt(2);

  { сім клацань по вишні }
  EggInit(E);
  for I := 1 to 6 do
    Check(not EggCherryClick(E, I * 200), 'клацання ' + IntToStr(I) + ' ще не запускає');
  Check(EggCherryClick(E, 1400), 'сьоме запускає');
  Check(E.Kind = eeSprout, 'це кісточка');
  EggInit(E);
  for I := 1 to 6 do
    EggCherryClick(E, I * 200);
  Check(not EggCherryClick(E, 5000), 'довга пауза починає спочатку');

  { абетка }
  EggInit(E);
  Count := 0;
  for I := 0 to AlphabetCount - 1 do
  begin
    Check(not EggType(E, ''), 'порожній набір не перебиває');
    if EggType(E, EggLetter(I)) then
      Inc(Count);
  end;
  Check((Count = 1) and (E.Kind = eeLetters), 'уся абетка запускає літери');
  Check((EggLetter(-1) = '') and (EggLetter(AlphabetCount) = ''),
    'межі номера літери повертають порожній рядок');
  EggInit(E);
  Count := 0;
  for I := 0 to AlphabetCount - 1 do
    if EggType(E, Copy(UpperAlphabet, I * 2 + 1, 2)) then
      Inc(Count);
  Check((Count = 1) and (E.Kind = eeLetters), 'велика абетка запускає літери');
  EggInit(E);
  for I := 0 to 5 do
    EggType(E, EggLetter(I));
  EggType(E, 'x');
  Check(E.AlphaPos = 0, 'чужа літера скидає');
  EggType(E, EggLetter(0));
  EggType(E, EggLetter(1));
  EggType(E, EggLetter(0));
  Check(E.AlphaPos = 1, '"а" посеред набору починає спочатку');

  { дати }
  EggFirstRun := 0;
  EggSeenDay := 0;
  EggInit(E);
  Check(not EggDate(E, 1970, 4, 20), 'давній годинник: нічого');
  Check((EggFirstRun = 0) and (E.Kind = eeNone), 'давній годинник не запам''ятовується');
  Check(EggDate(E, 2027, 2, 1) and (EggFirstRun = 20270201) and (E.Kind = eeNone), 'перший запуск');
  Check(not EggDate(E, 2027, 2, 1), 'удруге зберігати нічого');
  Check(EggDate(E, 2027, 4, 20) and (E.Kind = eeBlossom), 'весною цвіте');
  EggInit(E);
  Check(not EggDate(E, 2027, 4, 20) and (E.Kind = eeNone), 'того ж дня не повторюється');
  Check(EggDate(E, 2027, 4, 21) and (E.Kind = eeBlossom), 'наступного дня знову');
  EggInit(E);
  Check(EggDate(E, 2028, 2, 1) and (E.Kind = eeCake) and (E.Years = 1), 'річниця: торт');
  Check(EggSeasonGarden(3, 9) and not EggSeasonGarden(3, 10), 'садок лише 9 березня');
  Check(EggSeasonBlossom(4, 10) and EggSeasonBlossom(5, 10) and not EggSeasonBlossom(4, 9) and
    not EggSeasonBlossom(5, 11), 'межі цвітіння');

  { усе минає саме }
  for Count := eeBlossom to eeCake do
  begin
    EggInit(E);
    E.Kind := Count;
    for I := 1 to EggLength(Count) do
      EggTick(E);
    Check((EggLength(Count) > 0) and (E.Kind = eeNone), 'сюрприз ' + IntToStr(Count) + ' закінчується');
  end;

  { в оболонці: вишня в стрічці, клавіатура, малювання }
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
  Check(Wm.Egg.Kind = eeSprout, 'сім клацань по вишні крізь ядро оболонки');
  Check(not Wm.MenuOpen, 'меню не відкрилось');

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
    Check(Same(F, Full), 'сюрприз ' + IntToStr(I) + ' збігається з еталонним малюванням');
  end;
  { після сюрпризу кадр той самий, що й був: лише малювання, жодних слідів }
  Wm.Egg.Kind := eeCake;
  Wm.Egg.Frame := EggLength(eeCake) - 1;
  WmPaintAll(Wm, F);
  SetLength(Damage, 0);
  WmEggTick(Wm, Damage);
  WmPaint(Wm, F, Damage);
  Check((Wm.Egg.Kind = eeNone) and Same(F, Plain), 'після кінця кадр чистий');
  Wm.EggGarden := True;
  WmPaintAll(Wm, F);
  Check(not Same(F, Plain), '9 березня рядок на столі');
  Wm.EggGarden := False;

  { налаштування пам'ятають перший запуск і день сюрпризу }
  EggFirstRun := 20270201;
  EggSeenDay := 20270421;
  PrefsCollect(Prefs);
  Back := Prefs;
  Back.EggFirst := 0;
  Back.EggSeen := 0;
  Check(SettingsParse(SettingsSerialize(Prefs), Back) = '', 'налаштування читаються');
  Check((Back.EggFirst = 20270201) and (Back.EggSeen = 20270421), 'дати пережили запис');
  Check(SettingsParse('easter.seen=абищо', Back) = '', 'зіпсоване значення не ламає налаштувань');

  { знімки для перегляду }
  WmInit(Wm, 320, 200);
  Shot('blossom', eeBlossom, 45, 0, False);
  Shot('sprout', eeSprout, 58, 0, False);
  Shot('letters', eeLetters, 60, 0, False);
  Shot('cake', eeCake, 60, 1, False);
  Shot('garden', eeNone, 0, 0, True);

  if Fails = 0 then
    WriteLn('vy_easter: усі ', Checks, ' перевірок пройшли')
  else
  begin
    WriteLn('vy_easter: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
