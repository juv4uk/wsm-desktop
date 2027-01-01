{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест «драйвер — окремий пакет покоління» (ADR 0050, крок 4, #3531).

  Перша частина - зразковий драйвер із власною одиницею в теці пакета:
  декларація system.cpu-level=v1 з source.1/project.1/compiler.1=fpc і
  device.1/driver.1 (ADR 0050) збирає його через bazar_system_build, і пакет
  лягає в сховище та кеш як звичайний пакет покоління: тека
  <ім'я-версія>-<7hex> із виконуваним файлом run=, nar/<id>.nar, рівно один
  narinfo, index.txt і system.manifest, який розбирається з цим index.txt.

  Друга частина - зламаний драйвер: програма пакета посилається на одиницю
  wsm_xhci, якої в теці пакета немає. Збірка відмовляє з причиною
  (FPC не знайшов одиницю) і не лишає ні кешу, ні каталогу в сховищі.

  Третя частина - справжній drivers/xhci: картка розбирається (id=xhci,
  hw=v1, needs.1=kernel-0.1.0-fdf1126, run=xhci, icon=icon.txt), значок
  придатний, проєкт справді кличе wsm.kernel_xhci, а needs.1 є в опублікованому
  bazar/index.txt. Збірка цього пакета з декларації чесно відмовляє: модулі
  драйвера лежать у дереві ядра (kernel/src, kernel/, ui/src), а bazar build
  компілює пакет лише з його власної теки джерел, тож FPC не знаходить
  wsm.kernel_xhci. Самотест вимагає саме цієї відмови з цією причиною:
  підміняти успіх тут не можна.

  Нічого поза TMP самотест не чіпає. Без FPC друкує SKIP; WSM_REQUIRE_FPC=1
  робить це помилкою.
}
program bazar_driver_package_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, cwstring,
  bazar_system_build, bazar_system_manifest, bazar_nar, vy_card,
  wsm_utf8_locale;

var
  Total, Failed: LongInt;
  Work: string;
  Counter: LongInt = 0;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  if Text <> '' then
    F.WriteBuffer(Text[1], Length(Text));
  F.Free;
end;

function ReadText(const Path: string): string;
var
  F: TFileStream;
begin
  ReadText := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  SetLength(ReadText, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(ReadText[1], F.Size);
  F.Free;
end;

function IconText: string;
var
  I: LongInt;
begin
  IconText := '';
  for I := 1 to 32 do
    IconText := IconText + StringOfChar('.', 32) + #10;
end;

function NewDir(const Prefix: string): string;
begin
  Inc(Counter);
  NewDir := Work + PathDelim + Prefix + IntToStr(Counter);
end;

function FindFpc: string;
begin
  FindFpc := GetEnvironmentVariable('FPC');
  if FindFpc = '' then
    FindFpc := 'fpc';
  { Просте ім'я (як у make: FPC=fpc) шукаємо в PATH, бо TProcess шлях не шукає. }
  if ExtractFilePath(FindFpc) = '' then
    FindFpc := ExeSearch(FindFpc + {$IFDEF WINDOWS}'.exe'{$ELSE}''{$ENDIF},
      GetEnvironmentVariable('PATH'));
end;

{ Тека справжнього пакета-драйвера в дереві: tools/pascal -> ../../drivers/xhci. }
function DriverDir: string;
var
  Candidate: string;
begin
  Candidate := ExpandFileName(IncludeTrailingPathDelimiter(GetCurrentDir) +
    '..' + PathDelim + '..' + PathDelim + 'drivers' + PathDelim + 'xhci');
  if not FileExists(Candidate + PathDelim + 'package.card') then
    Candidate := ExpandFileName(
      IncludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0))) +
      '..' + PathDelim + '..' + PathDelim + 'drivers' + PathDelim + 'xhci');
  DriverDir := Candidate;
end;

{ ---- зразковий драйвер у тимчасовій теці ---- }

{ Картка пакета-драйвера у форматі card=2: hw= і needs.N дозволені лише там. }
function DriverCard(const Id, Version: string; WithNeed: Boolean): string;
begin
  DriverCard := 'card=2'#10 +
    'id=' + Id + #10 +
    'version=' + Version + #10 +
    'title=Драйвер xHCI (зразок)'#10 +
    'licence=LicenseRef-VOLNOSTI'#10 +
    'system=0.1'#10 +
    'hw=v1'#10 +
    'icon=icon.txt'#10 +
    'run=xhci'#10;
  if WithNeed then
    DriverCard := DriverCard + 'needs.1=kernel-0.1.0-fdf1126'#10;
end;

{ Тека джерел драйвера: package.card, значок, програма xhci.pas і, коли
  WithUnit, одиниця UsesUnit у тій самій теці пакета. WithUnit = False
  лишає програму з посиланням на неіснуючу одиницю: саме так відмовляє
  справжній drivers/xhci, бо його модулі лежать у дереві ядра. }
function MakeDriverSource(const Id, Version, UsesUnit: string;
  WithUnit: Boolean): string;
var
  Dir, Prog, UnitText: string;
begin
  Dir := NewDir('src');
  ForceDirectories(Dir);
  WriteText(Dir + PathDelim + 'package.card', DriverCard(Id, Version, False));
  WriteText(Dir + PathDelim + 'icon.txt', IconText);
  Prog := '{$mode fpc}{$H+}{$CODEPAGE UTF8}'#10 +
    'program xhci;'#10 +
    'uses'#10 +
    '  ' + UsesUnit + ';'#10 +
    'begin'#10 +
    '  xhci_driver_probe;'#10 +
    'end.'#10;
  if not WithUnit then
    Prog := '{$mode fpc}{$H+}{$CODEPAGE UTF8}'#10 +
      'program xhci;'#10 +
      'uses'#10 +
      '  ' + UsesUnit + ';'#10 +
      'begin'#10 +
      '  WriteLn(''xhci'');'#10 +
      'end.'#10;
  WriteText(Dir + PathDelim + 'xhci.pas', Prog);
  if WithUnit then
  begin
    UnitText := '{$mode fpc}{$H+}{$CODEPAGE UTF8}'#10 +
      'unit ' + UsesUnit + ';'#10 +
      'interface'#10 +
      'procedure xhci_driver_probe;'#10 +
      'implementation'#10 +
      'procedure xhci_driver_probe;'#10 +
      'begin'#10 +
      '  WriteLn(''xhci: драйвер зібрано'');'#10 +
      'end;'#10 +
      'end.'#10;
    WriteText(Dir + PathDelim + UsesUnit + '.pas', UnitText);
  end;
  MakeDriverSource := Dir;
end;

{ Декларація з одним пакетом-драйвером. Extra стоїть там, де його чекає
  канонічний порядок: compiler.N і пари device.N/driver.N - до boot.*. }
function DriverDecl(const SourceDir, IdVersion, Extra: string): string;
begin
  DriverDecl := 'declaration=1'#10 +
    'system.name=driver-test'#10 +
    'system.cpu-level=v1'#10 +
    'package-count=1'#10 +
    'package.1=' + IdVersion + #10 +
    'source.1=' + SourceDir + #10 +
    'project.1=xhci.pas'#10 +
    Extra +
    'boot.loader=BOOTX64.EFI'#10 +
    'boot.kernel=kernel-x86_64'#10;
end;

{ Каталог сховища пакета Stem-<7hex>: рівно один, інакше '!' або ''. }
function StoreId(const Root, Stem: string): string;
var
  SR: TSearchRec;
  Name: string;
begin
  StoreId := '';
  if FindFirst(IncludeTrailingPathDelimiter(Root) + Stem + '-*',
    faDirectory, SR) = 0 then
  begin
    repeat
      Name := SR.Name;
      if ((SR.Attr and faDirectory) <> 0) and (Name <> '.') and (Name <> '..') and
         (Length(Name) = Length(Stem) + 8) then
      begin
        if StoreId <> '' then
          StoreId := '!'
        else
          StoreId := Name;
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

function NarInfoCount(const Dir: string): LongInt;
var
  SR: TSearchRec;
  Name: string;
begin
  NarInfoCount := 0;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.narinfo',
    faAnyFile, SR) = 0 then
  begin
    repeat
      Name := SR.Name;
      if (Name <> '.') and (Name <> '..') and
         ((SR.Attr and faDirectory) = 0) then
        Inc(NarInfoCount);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

{ ---- 1. зразковий драйвер збирається з декларації й лягає в кеш ---- }

procedure TestStandInDriver(const FpcPath: string);
var
  Dir, DeclPath, Root, OutDir, Err, Id, IndexText, ManifestText, NarInfo: string;
  Manifest: TSystemManifest;
  Card: TCard;
  Ok: Boolean;
begin
  Dir := MakeDriverSource('xhci-standin', '0.1.0', 'xhci_driver', True);
  DeclPath := Work + PathDelim + 'decl-standin.txt';
  { Пара device.N/driver.N - так драйвер оголошує декларація (ADR 0050). }
  WriteText(DeclPath, DriverDecl(Dir, 'xhci-standin-0.1.0',
    'compiler.1=fpc'#10 +
    'device.1=pci:1b21:1142'#10 +
    'driver.1=xhci-standin-0.1.0'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, FpcPath, '', 0, 1, 0, False, Err);
  Check('зразковий драйвер: збірка з декларації успішна', Ok);
  if not Ok then
  begin
    WriteLn(StdErr, 'збірка драйвера: ', Err);
    Exit;
  end;

  Id := StoreId(Root, 'xhci-standin-0.1.0');
  Check('у сховищі рівно один каталог xhci-standin-0.1.0-<7hex>',
    (Id <> '') and (Id <> '!'));
  if (Id = '') or (Id = '!') then
    Exit;
  Check('драйвер скомпільовано в run-файл пакета',
    FileExists(Root + PathDelim + Id + PathDelim + 'xhci'));
  Check('NAR у кеші: nar/<id>.nar',
    FileExists(OutDir + PathDelim + 'nar' + PathDelim + Id + '.nar'));
  Check('у кеші рівно один narinfo', NarInfoCount(OutDir) = 1);
  Check('index.txt і system.manifest у кеші',
    FileExists(OutDir + PathDelim + 'index.txt') and
    FileExists(OutDir + PathDelim + 'system.manifest'));

  IndexText := ReadText(OutDir + PathDelim + 'index.txt');
  ManifestText := ReadText(OutDir + PathDelim + 'system.manifest');
  NarInfo := Copy(IndexText, Length(Id) + 2, Length(IndexText));
  Check('index.txt називає id і narinfo',
    (Pos(Id + ' ', IndexText) = 1) and (Pos('.narinfo', NarInfo) > 0));
  Check('system.manifest розбирається з цим index.txt',
    BazarSystemManifestParse(ManifestText, IndexText, Manifest, Err));
  Check('маніфест покоління: покоління 1, один пакет-драйвер',
    (Manifest.Generation = 1) and (not Manifest.HasPrevious) and
    (Length(Manifest.PackageIds) = 1) and (Manifest.PackageIds[0] = Id));

  { Картка в пакеті лишилася собою: hw=v1 і жодних потреб, яких не оголошено. }
  Check('картка пакета в сховищі розбирається',
    CardParse(ReadText(Root + PathDelim + Id + PathDelim + 'package.card'),
      Card, Err));
  Check('картка в сховищі: id, версія, hw=v1, run=xhci',
    (Card.Id = 'xhci-standin') and (Card.Version = '0.1.0') and
    (Card.HardwareLevel = 1) and (Card.Run = 'xhci') and (Card.NeedCount = 0));
end;

{ ---- 2. зламаний драйвер: немає одиниці, яку кличе програма ---- }

procedure TestBrokenDriver(const FpcPath: string);
var
  Dir, DeclPath, Root, OutDir, Err: string;
  Ok: Boolean;
begin
  Dir := MakeDriverSource('xhci-broken', '0.1.0', 'wsm_xhci', False);
  DeclPath := Work + PathDelim + 'decl-broken.txt';
  WriteText(DeclPath, DriverDecl(Dir, 'xhci-broken-0.1.0', 'compiler.1=fpc'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, FpcPath, '', 0, 1, 0, False, Err);
  Check('зламаний драйвер: відмова', not Ok);
  Check('зламаний драйвер: причина називає незнайдену одиницю',
    Pos('wsm_xhci', Err) > 0);
  if Pos('wsm_xhci', Err) = 0 then
    WriteLn(StdErr, 'відмова: ', Err);
  Check('зламаний драйвер: кешу не створено', not DirectoryExists(OutDir));
  Check('зламаний драйвер: у сховищі немає каталогу пакета',
    StoreId(Root, 'xhci-broken-0.1.0') = '');
end;

{ ---- 3. справжній drivers/xhci у дереві ---- }

procedure TestRealDriverCard;
var
  Dir, Err, IndexText: string;
  Card: TCard;
  Icon: TCardIcon;
begin
  Dir := DriverDir;
  Check('тека drivers/xhci у дереві є',
    FileExists(Dir + PathDelim + 'package.card'));
  if not FileExists(Dir + PathDelim + 'package.card') then
    Exit;
  Check('картка drivers/xhci/package.card розбирається',
    CardParse(ReadText(Dir + PathDelim + 'package.card'), Card, Err));
  if Err <> '' then
    WriteLn(StdErr, 'картка драйвера: ', Err);
  Check('картка драйвера: id=xhci, version=0.1.0, hw=v1, run=xhci, icon=icon.txt',
    (Card.Id = 'xhci') and (Card.Version = '0.1.0') and
    (Card.HardwareLevel = 1) and (Card.Run = 'xhci') and
    (Card.Icon = 'icon.txt') and (Card.FormatVersion = 2));
  Check('картка драйвера: одна залежність, kernel-0.1.0-fdf1126',
    (Card.NeedCount = 1) and (Card.Needs[0] = 'kernel-0.1.0-fdf1126'));
  Check('значок драйвера придатний',
    CardIconParse(ReadText(Dir + PathDelim + 'icon.txt'), Icon, Err));
  Check('проєкт драйвера кличе wsm.kernel_xhci',
    Pos('wsm.kernel_xhci', ReadText(Dir + PathDelim + 'xhci.pas')) > 0);

  { needs.1 має бути справжнім ID з опублікованого кешу, а не вигаданим. }
  IndexText := ReadText(ExpandFileName(IncludeTrailingPathDelimiter(
    GetCurrentDir) + '..' + PathDelim + '..' + PathDelim + 'bazar' +
    PathDelim + 'index.txt'));
  if IndexText = '' then
    WriteLn('SKIP  bazar/index.txt не знайдено: залежність драйвера не звірено')
  else
    Check('needs.1 драйвера є в bazar/index.txt',
      Pos('kernel-0.1.0-fdf1126 ', IndexText) > 0);
end;

{ Справжній драйвер збирається з декларації й ЧЕСНО відмовляє: його модулі
  лежать у дереві ядра, а bazar build компілює пакет лише з теки пакета. }
procedure TestRealDriverBuild(const FpcPath: string);
var
  Dir, DeclPath, Root, OutDir, Err: string;
  Ok: Boolean;
begin
  Dir := DriverDir;
  if not FileExists(Dir + PathDelim + 'package.card') then
    Exit;
  DeclPath := Work + PathDelim + 'decl-real.txt';
  WriteText(DeclPath, DriverDecl(Dir, 'xhci-0.1.0',
    'compiler.1=fpc'#10 +
    'device.1=pci:1b21:1142'#10 +
    'driver.1=xhci-0.1.0'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, FpcPath, '', 0, 1, 0, False, Err);
  Check('справжній drivers/xhci: збірка відмовляє, а не вдає успіх', not Ok);
  Check('справжній drivers/xhci: причина - немає одиниці wsm.kernel_xhci',
    Pos('wsm.kernel_xhci', Err) > 0);
  if Pos('wsm.kernel_xhci', Err) = 0 then
    WriteLn(StdErr, 'відмова: ', Err);
  Check('справжній drivers/xhci: кешу не створено', not DirectoryExists(OutDir));
  Check('справжній drivers/xhci: у сховищі немає каталогу пакета',
    StoreId(Root, 'xhci-0.1.0') = '');
end;

var
  FpcPath: string;
begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'bazar-driver-package-selftest-' + IntToStr(GetTickCount64);
  ForceDirectories(Work);

  TestRealDriverCard;

  FpcPath := FindFpc;
  if (FpcPath = '') or not FileExists(FpcPath) then
  begin
    if GetEnvironmentVariable('WSM_REQUIRE_FPC') = '1' then
      Check('FPC не знайдено, а WSM_REQUIRE_FPC=1', False)
    else
      WriteLn('SKIP  FPC не знайдено: збірку драйвера пропущено');
  end
  else
  begin
    TestStandInDriver(FpcPath);
    TestBrokenDriver(FpcPath);
    TestRealDriverBuild(FpcPath);
  end;

  RemoveTree(Work);
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_DRIVER_PACKAGE_SELFTEST_OK');
end.
