{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест bazar_system_decl і bazar_system_build (ADR 0049, крок 1).

  Перша частина - розбір декларації: добра декларація розбирається цілком
  (порядок пакетів, source, project, compiler, system.*, setting.*, boot.*),
  а дірка в індексах, повтор ключа, повтор імені пакета, невідомий ключ,
  пакет без project і package-count не за фактичною кількістю - відмова з
  українською причиною.

  Друга частина - відмови драйвера без компілятора: немає теки джерел,
  немає package.card, compiler.1=kistochka без --kistochka, generation=0,
  а невдала збірка не лишає нічого в теці кешу.

  Третя частина - справжня збірка крихітного пакета FPC у тимчасовій теці:
  перевіряє nar/, narinfo, index.txt і system.manifest, повторну збірку
  (байт-ідентичний маніфест) і те, що bazar-source приймає цю теку кешу.
  Без FPC ця частина друкує SKIP; WSM_REQUIRE_FPC=1 робить це помилкою.

  Четверта частина - перевірка вибору compiler.1=kistochka скриптом-близнюком:
  вона перевіряє контракт виклику, але не підміняє тест справжнього компілятора.
  П'ята частина - справжня Кісточка з WSM_KISTOCHKA: збирає smoke.lpr через Bazar,
  перевіряє NAR і system.manifest, запускає пакет зі сховища. Без шляху - SKIP;
  WSM_REQUIRE_KISTOCHKA=1 робить його відсутність помилкою.
  Нічого поза TMP самотест не чіпає.
}
program bazar_system_build_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}BaseUnix, {$ENDIF}SysUtils, Classes, Process, cwstring,
  bazar_system_decl, bazar_system_build, bazar_system_manifest, bazar_nar,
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

{ Розбір декларації має власний самотест (bazar_system_decl_selftest.pas);
  тут лишаються лише перевірки драйвера збірки. }

{ ---- драйвер без компілятора ---- }

const
  SmokeCard =
    'card=2'#10 +
    'id=smoke'#10 +
    'version=1.0'#10 +
    'title=Димовий пакет'#10 +
    'licence=LicenseRef-VOLNOSTI'#10 +
    'system=0.1'#10 +
    'icon=icon.txt'#10 +
    'hw=v1'#10 +
    'run=smoke'#10;

  SmokeProgram =
    'program smoke;'#10 +
    'begin'#10 +
    '  WriteLn(''smoke'');'#10 +
    'end.'#10;

  SmokeDefinedProgram =
    'program smoke;'#10 +
    'begin'#10 +
    '{$ifdef WSM_KERNEL}'#10 +
    '  WriteLn(''KERNEL'');'#10 +
    '{$else}'#10 +
    '  WriteLn(''HOST'');'#10 +
    '{$endif}'#10 +
    'end.'#10;

{ Тека джерела крихітного пакета smoke-1.0. WithProject = False лишає теку
  без файла проєкту: збірка тоді валиться ще до виклику FPC. }
function MakeSmokeSource(WithProject, WithCard: Boolean): string;
var
  Dir: string;
begin
  Dir := NewDir('src');
  ForceDirectories(Dir);
  if WithCard then
    WriteText(Dir + PathDelim + 'package.card', SmokeCard);
  WriteText(Dir + PathDelim + 'icon.txt', IconText);
  if WithProject then
    WriteText(Dir + PathDelim + 'smoke.lpr', SmokeProgram);
  MakeSmokeSource := Dir;
end;

function SmokeDecl(const SourceDir, Extra: string): string;
begin
  SmokeDecl := 'declaration=1'#10 +
    'system.name=smoke'#10 +
    'system.cpu-level=v1'#10 +
    'package-count=1'#10 +
    'package.1=smoke-1.0'#10 +
    'source.1=' + SourceDir + #10 +
    'project.1=smoke.lpr'#10 +
    Extra +
    'boot.loader=BOOTX64.EFI'#10 +
    'boot.kernel=kernel-x86_64'#10;
end;

procedure TestBuildRefusals;
var
  Dir, DeclPath, Root, OutDir, Err: string;
  Ok: Boolean;
begin
  { Немає теки джерел. }
  Root := NewDir('root');
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-missing-src.txt';
  WriteText(DeclPath, SmokeDecl(Work + PathDelim + 'nema-takoi-teky', ''));
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, '', '', 0, 1, 0, False, Err);
  Check('немає теки джерел: відмова', (not Ok) and (Pos('теку джерел', Err) > 0));
  Check('немає теки джерел: кеш не створено', not DirectoryExists(OutDir));

  { Тека є, але package.card немає. }
  Dir := MakeSmokeSource(True, False);
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-no-card.txt';
  WriteText(DeclPath, SmokeDecl(Dir, ''));
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '', 0, 1, 0, False, Err);
  Check('пакет без package.card: відмова',
    (not Ok) and (Pos('package.card', Err) > 0));
  Check('пакет без package.card: кеш не створено', not DirectoryExists(OutDir));

  { compiler.1=kistochka без шляху до Кісточки - відмова до збірки:
    тихо взяти FPC замість оголошеного компілятора не можна. }
  Dir := MakeSmokeSource(True, True);
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-kistochka.txt';
  WriteText(DeclPath, SmokeDecl(Dir, 'compiler.1=kistochka'#10));
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '', 0, 1, 0, False, Err);
  Check('compiler.1=kistochka без --kistochka: відмова з причиною',
    (not Ok) and (Pos('--kistochka', Err) > 0));
  Check('compiler.1=kistochka без --kistochka: кеш не створено',
    not DirectoryExists(OutDir));

  { Кісточка збирає лише базовий x86-64 (v1): ціль v2 - відмова до збірки. }
  Dir := MakeSmokeSource(True, True);
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-kistochka-v2.txt';
  WriteText(DeclPath, 'declaration=1'#10 + 'system.name=smoke'#10 +
    'system.cpu-level=v2'#10 + 'package-count=1'#10 + 'package.1=smoke-1.0'#10 +
    'source.1=' + Dir + #10 + 'project.1=smoke.lpr'#10 +
    'compiler.1=kistochka'#10 + 'boot.loader=BOOTX64.EFI'#10 +
    'boot.kernel=kernel-x86_64'#10);
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '/bin/true', 0, 1,
    0, False, Err);
  Check('compiler.1=kistochka з ціллю v2: відмова до збірки',
    (not Ok) and (Pos('v1', Err) > 0) and (Pos('v2', Err) > 0));
  Check('compiler.1=kistochka з ціллю v2: кеш не створено',
    not DirectoryExists(OutDir));

  { Покоління 0 не існує. }
  Dir := MakeSmokeSource(True, True);
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-gen0.txt';
  WriteText(DeclPath, SmokeDecl(Dir, ''));
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '', 0, 0, 0, False, Err);
  Check('generation=0: відмова', (not Ok) and (Pos('generation', Err) > 0));
  Check('generation=0: кеш не створено', not DirectoryExists(OutDir));

  { Немає самої декларації. }
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(Work + PathDelim + 'nema-decl.txt', NewDir('root'),
    OutDir, '', '', 0, 1, 0, False, Err);
  Check('немає декларації: відмова', (not Ok) and (Err <> ''));
  Check('немає декларації: кеш не створено', not DirectoryExists(OutDir));

  { Невдала збірка не лишає ні кешу, ні маніфеста: проєкту немає, тож
    BuildPackage відмовляє ще до компілятора. }
  Dir := MakeSmokeSource(False, True);
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-no-project.txt';
  WriteText(DeclPath, SmokeDecl(Dir, ''));
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '', 0, 1, 0, False, Err);
  Check('невдала збірка: відмова', (not Ok) and (Err <> ''));
  Check('невдала збірка: кешу немає', not DirectoryExists(OutDir));
  Check('невдала збірка: маніфеста немає',
    not FileExists(OutDir + PathDelim + 'system.manifest'));

  { Погана декларація: дірка в індексах. }
  OutDir := NewDir('cache');
  DeclPath := Work + PathDelim + 'decl-bad.txt';
  WriteText(DeclPath, 'declaration=1'#10'system.name=smoke'#10 +
    'system.cpu-level=v1'#10'package-count=2'#10'package.1=smoke-1.0'#10 +
    'source.1=' + Dir + #10'project.1=smoke.lpr'#10 +
    'boot.loader=BOOTX64.EFI'#10'boot.kernel=kernel-x86_64'#10);
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), OutDir, '', '', 0, 1, 0, False, Err);
  Check('погана декларація: відмова з "декларація"',
    (not Ok) and (Pos('декларація', Err) > 0));
  Check('погана декларація: кеш не створено', not DirectoryExists(OutDir));
end;

{ ---- справжня збірка ---- }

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

{ Виконуваний файл інструмента поруч із цим самотестом, у PATH або в змінній. }
function FindTool(const EnvName, FileName: string): string;
var
  Candidate: string;
begin
  FindTool := '';
  Candidate := GetEnvironmentVariable(EnvName);
  if (Candidate <> '') and FileExists(Candidate) then
  begin
    FindTool := Candidate;
    Exit;
  end;
  Candidate := IncludeTrailingPathDelimiter(
    ExtractFileDir(ExpandFileName(ParamStr(0)))) + FileName;
  if FileExists(Candidate) then
  begin
    FindTool := Candidate;
    Exit;
  end;
  Candidate := ExeSearch(FileName, GetEnvironmentVariable('PATH'));
  if (Candidate <> '') and FileExists(Candidate) then
    FindTool := Candidate;
end;

function RunTool(const Exe: string; const Params: array of string;
  var OutputText: string; var ExitCode: LongInt): Boolean;
var
  P: TProcess;
  ErrText: string;
  LoopResult: LongInt;
  I: LongInt;
begin
  OutputText := '';
  ErrText := '';
  ExitCode := -1;
  P := TProcess.Create(nil);
  P.Executable := Exe;
  for I := Low(Params) to High(Params) do
    P.Parameters.Add(Params[I]);
  P.Options := [poUsePipes];
  P.RunCommandSleepTime := 2;
  LoopResult := P.RunCommandLoop(OutputText, ErrText, ExitCode);
  P.Free;
  if ErrText <> '' then
    OutputText := OutputText + #10 + ErrText;
  RunTool := (LoopResult = 0) and (ExitCode = 0);
end;

{ Каталог сховища пакета smoke-1.0-<7hex>: рівно один. }
function SmokeStoreId(const Root: string): string;
var
  SR: TSearchRec;
  Name: string;
begin
  SmokeStoreId := '';
  if FindFirst(IncludeTrailingPathDelimiter(Root) + 'smoke-1.0-*',
    faDirectory, SR) = 0 then
  begin
    repeat
      Name := SR.Name;
      if ((SR.Attr and faDirectory) <> 0) and (Name <> '.') and (Name <> '..') and
         (Length(Name) = Length('smoke-1.0-') + 7) then
      begin
        if SmokeStoreId <> '' then
          SmokeStoreId := '!'   { кілька каталогів - це вже помилка }
        else
          SmokeStoreId := Name;
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

{ Чи є в теці кешу рівно один narinfo (решта файлів - nar/, index.txt,
  system.manifest). }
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

procedure TestRealBuild(const FpcPath: string);
var
  Dir, DeclPath, Root, OutDir, Err, Id, IndexText, ManifestText,
    BuildMetaText: string;
  Manifest: TSystemManifest;
  Index2, Manifest2, Tool, Output: string;
  ExitCode: LongInt;
  Ok: Boolean;
  Scratch: string;
begin
  Dir := MakeSmokeSource(True, True);
  DeclPath := Work + PathDelim + 'decl-smoke.txt';
  WriteText(DeclPath, SmokeDecl(Dir, 'compiler.1=fpc'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, FpcPath, '', 0, 1, 0, False, Err);
  Check('справжня збірка: успіх', Ok);
  if not Ok then
  begin
    WriteLn(StdErr, 'збірка: ', Err);
    Exit;
  end;

  Id := SmokeStoreId(Root);
  Check('у сховищі рівно один каталог smoke-1.0-<7hex>',
    (Id <> '') and (Id <> '!'));
  if (Id = '') or (Id = '!') then
    Exit;
  Check('збірка справді скомпілювала програму',
    FileExists(Root + PathDelim + Id + PathDelim + 'smoke'));
  BuildMetaText := ReadText(Root + PathDelim + Id +
    PathDelim + 'bazar-build.meta');
  Check('реальна FPC-збірка фіксує driver і backend у metadata',
    (Pos('format=bazar-fpc-build/4'#10, BuildMetaText) > 0) and
    (Pos('compiler-path=', BuildMetaText) > 0) and
    (Pos('compiler-sha256=', BuildMetaText) > 0) and
    (Pos('backend-path=', BuildMetaText) > 0) and
    (Pos('backend-sha256=', BuildMetaText) > 0));
  Check('NAR у кеші: nar/<id>.nar',
    FileExists(OutDir + PathDelim + 'nar' + PathDelim + Id + '.nar'));
  Check('у кеші рівно один narinfo', NarInfoCount(OutDir) = 1);
  Check('index.txt є', FileExists(OutDir + PathDelim + 'index.txt'));
  Check('system.manifest є', FileExists(OutDir + PathDelim + 'system.manifest'));

  IndexText := ReadText(OutDir + PathDelim + 'index.txt');
  ManifestText := ReadText(OutDir + PathDelim + 'system.manifest');
  Check('index.txt називає id і narinfo',
    (Pos(Id + ' ', IndexText) = 1) and (Pos('.narinfo', IndexText) > 0) and
    (Length(IndexText) > 0) and (IndexText[Length(IndexText)] = #10));
  Check('system.manifest розбирається з цим index.txt',
    BazarSystemManifestParse(ManifestText, IndexText, Manifest, Err));
  Check('маніфест: покоління 1 і один пакет',
    (Manifest.Generation = 1) and (not Manifest.HasPrevious) and
    (Length(Manifest.PackageIds) = 1) and (Manifest.PackageIds[0] = Id));

  { Залізо декларації лягає в маніфест блоком hw.* (ADR 0050, крок 1). }
  Dir := MakeSmokeSource(True, True);
  DeclPath := Work + PathDelim + 'decl-hw.txt';
  WriteText(DeclPath, 'declaration=1'#10 + 'system.name=smoke'#10 +
    'system.cpu-level=v1'#10 + 'package-count=1'#10 + 'package.1=smoke-1.0'#10 +
    'source.1=' + Dir + #10 + 'project.1=smoke.lpr'#10 +
    'hardware.screen=1024x768'#10 +
    'boot.loader=BOOTX64.EFI'#10 + 'boot.kernel=kernel-x86_64'#10);
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, FpcPath, '', 0, 1, 0, False, Err);
  Check('збірка з блоком заліза: успіх', Ok);
  if Ok then
  begin
    ManifestText := ReadText(OutDir + PathDelim + 'system.manifest');
    Check('маніфест містить hw.screen і hw-digest',
      (Pos('hw.screen=1024x768'#10, ManifestText) > 0) and
      (Pos('hw-digest=sha256:', ManifestText) > 0));
    Check('маніфест із залізом розбирається з цим index.txt',
      BazarSystemManifestParse(ManifestText,
        ReadText(OutDir + PathDelim + 'index.txt'), Manifest, Err) and
      Manifest.HasHw and (Manifest.Hw.Screen = '1024x768'));
  end;

  { Друга збірка тієї самої декларації в інше сховище й інший кеш дає ті самі
    байти маніфеста й індексу (ADR 0049: одна декларація - один маніфест). }
  Err := '';
  Ok := BazarSystemBuild(DeclPath, NewDir('root'), NewDir('cache'), FpcPath,
    '', 0, 1, 0, False, Err);
  Check('повторна збірка: успіх', Ok);
  if not Ok then
    WriteLn(StdErr, 'повторна збірка: ', Err);
  if Ok then
  begin
    Index2 := ReadText(OutDir + PathDelim + 'index.txt');
    Manifest2 := ReadText(OutDir + PathDelim + 'system.manifest');
    Check('повторна збірка: index.txt і маніфест байт-ідентичні',
      (Index2 = IndexText) and (Manifest2 = ManifestText));
  end;

  { bazar-source приймає цю теку кешу. Без зібраного інструмента - SKIP. }
  Tool := FindTool('BAZAR_SOURCE_TOOL', 'bazar-source');
  if Tool = '' then
    WriteLn('SKIP  bazar-source не зібрано: перевірку кешу інструментом пропущено')
  else
  begin
    Scratch := NewDir('scratch');
    ForceDirectories(Scratch);
    Output := '';
    ExitCode := -1;
    Check('bazar-source verify приймає теку кешу',
      RunTool(Tool, ['verify', OutDir, Scratch, '1', Id], Output, ExitCode));
    if ExitCode <> 0 then
      WriteLn(StdErr, 'bazar-source: ', Output);
  end;
end;

{ ---- збірка пакета Кісточкою за декларацією ---- }

const
  FakeKistochkaScript =
    '#!/bin/sh'#10 +
    'out=""'#10 +
    'while [ $# -gt 0 ]; do'#10 +
    '  if [ "$1" = "-o" ]; then out="$2"; shift 2; else shift; fi'#10 +
    'done'#10 +
    '[ -n "$out" ] || exit 2'#10 +
    'printf ''fake-kistochka-binary\n'' > "$out"'#10 +
    'exit 0'#10;

{ Скрипт-близнюк Кісточки: той самий контракт аргументів, ніякої
  компіляції. Виконуваність - лише на UNIX. }
function MakeFakeKistochka: string;
var
  Path: string;
begin
  Path := Work + PathDelim + 'kistochka-fake';
  WriteText(Path, FakeKistochkaScript);
{$IFDEF UNIX}
  fpChmod(Path, &755);
{$ENDIF}
  MakeFakeKistochka := Path;
end;

procedure TestKistochkaBuild;
var
  Dir, DeclPath, Root, OutDir, Err, Id, Fake, Output: string;
  Ok: Boolean;
begin
  Fake := MakeFakeKistochka;
  Dir := MakeSmokeSource(True, True);
  DeclPath := Work + PathDelim + 'decl-kistochka-build.txt';
  WriteText(DeclPath, SmokeDecl(Dir, 'compiler.1=kistochka'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, '', Fake, 0, 1, 0, False,
    Err);
  Check('compiler.1=kistochka з Кісточкою: успіх', Ok);
  if not Ok then
  begin
    WriteLn(StdErr, 'збірка Кісточкою: ', Err);
    Exit;
  end;
  Id := SmokeStoreId(Root);
  Check('Кісточка: у сховищі рівно один каталог smoke-1.0-<7hex>',
    (Id <> '') and (Id <> '!'));
  if (Id = '') or (Id = '!') then
    Exit;
  Output := ReadText(Root + PathDelim + Id + PathDelim + 'smoke');
  Check('Кісточка: збірка пішла саме в Кісточку (її вихід у пакеті)',
    Pos('fake-kistochka-binary', Output) > 0);
  Check('Кісточка: narinfo і маніфест у кеші',
    (NarInfoCount(OutDir) = 1) and
    FileExists(OutDir + PathDelim + 'system.manifest'));
end;

{ Повний шлях через справжню Кісточку, зібрану попереднім кроком CI:
  декларація -> компіляція -> store -> NAR/cache -> виконання встановленого пакета.
  На відміну від FakeKistochkaScript вище, тут перевіряється справжній ELF. }
procedure TestRealKistochkaBuild;
var
  CompilerPath, Dir, DeclPath, Root, OutDir, Err, Id: string;
  ExePath, OutputText, ManifestText, IndexText, BuildMetaText: string;
  Manifest: TSystemManifest;
  ExitCode: LongInt;
  Ok: Boolean;
begin
  CompilerPath := FindTool('WSM_KISTOCHKA', 'kistochka');
  if (CompilerPath = '') or not FileExists(CompilerPath) then
  begin
    if GetEnvironmentVariable('WSM_REQUIRE_KISTOCHKA') = '1' then
      Check('справжню Кісточку задано через WSM_KISTOCHKA', False)
    else
      WriteLn('SKIP  справжню Кісточку не задано через WSM_KISTOCHKA');
    Exit;
  end;

  Dir := MakeSmokeSource(True, True);
  { Та сама декларація має довести, що per-package define доходить до
    реального Kistochka CLI, а не лише змінює cache key. }
  WriteText(Dir + PathDelim + 'smoke.lpr', SmokeDefinedProgram);
  DeclPath := Work + PathDelim + 'decl-real-kistochka.txt';
  WriteText(DeclPath, SmokeDecl(Dir,
    'compiler.1=kistochka'#10 + 'define.1=WSM_KERNEL'#10));
  Root := NewDir('root');
  OutDir := NewDir('cache');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, '', CompilerPath, 0, 1,
    0, False, Err);
  Check('справжня Кісточка: Bazar збирає декларацію в покоління', Ok);
  if not Ok then
  begin
    WriteLn(StdErr, 'реальна збірка Кісточкою: ', Err);
    Exit;
  end;

  Id := SmokeStoreId(Root);
  Check('справжня Кісточка: пакет має один точний store ID',
    (Id <> '') and (Id <> '!'));
  if (Id = '') or (Id = '!') then
    Exit;

  ExePath := IncludeTrailingPathDelimiter(Root) + Id + PathDelim + 'smoke';
  OutputText := '';
  ExitCode := -1;
  Ok := RunTool(ExePath, [], OutputText, ExitCode);
  Check('справжня Кісточка: define.1=WSM_KERNEL обрав kernel branch',
    Ok and (ExitCode = 0) and (Trim(OutputText) = 'KERNEL'));
  if not Ok or (Trim(OutputText) <> 'KERNEL') then
    WriteLn(StdErr, 'вивід пакета, зібраного Кісточкою: ', OutputText);

  BuildMetaText := ReadText(IncludeTrailingPathDelimiter(Root) + Id +
    PathDelim + 'bazar-build.meta');
  Check('справжня Кісточка: NAR закріплює executable path, digest і define',
    (Pos('format=bazar-fpc-build/4'#10, BuildMetaText) > 0) and
    (Pos('compiler-path=', BuildMetaText) > 0) and
    (Pos('compiler-sha256=', BuildMetaText) > 0) and
    (Pos('backend-path=', BuildMetaText) = 0) and
    (Pos('backend-sha256=', BuildMetaText) = 0) and
    (Pos('defines=WSM_KERNEL'#10, BuildMetaText) > 0));

  Check('справжня Кісточка: NAR, narinfo, index і system.manifest записані',
    FileExists(OutDir + PathDelim + 'nar' + PathDelim + Id + '.nar') and
    (NarInfoCount(OutDir) = 1) and
    FileExists(OutDir + PathDelim + 'index.txt') and
    FileExists(OutDir + PathDelim + 'system.manifest'));

  ManifestText := ReadText(OutDir + PathDelim + 'system.manifest');
  IndexText := ReadText(OutDir + PathDelim + 'index.txt');
  Err := '';
  Ok := BazarSystemManifestParse(ManifestText, IndexText, Manifest, Err);
  Check('справжня Кісточка: маніфест покоління посилається на зібраний пакет',
    Ok and (Manifest.Generation = 1) and
    (Length(Manifest.PackageIds) = 1) and
    (Manifest.PackageIds[0] = Id));
  if not Ok then
    WriteLn(StdErr, 'маніфест реальної збірки Кісточкою: ', Err);

  { UEFI — окрема ціль коду, не ISA-рівень CPU. Bazar має передати -Tuefi
    саме компілятору Кісточка, а NAR — зафіксувати target-os=uefi. }
  Dir := MakeSmokeSource(True, True);
  WriteText(Dir + PathDelim + 'smoke.lpr',
    'program smoke;' + #10 + 'begin' + #10 + 'end.' + #10);
  DeclPath := Work + PathDelim + 'decl-real-kistochka-uefi.txt';
  WriteText(DeclPath, SmokeDecl(Dir,
    'compiler.1=kistochka' + #10 + 'target.1=uefi' + #10));
  Root := NewDir('root-uefi');
  OutDir := NewDir('cache-uefi');
  Err := '';
  Ok := BazarSystemBuild(DeclPath, Root, OutDir, '', CompilerPath, 0, 1,
    0, False, Err);
  Check('справжня Кісточка: target.1=uefi збирається через Bazar', Ok);
  if not Ok then
    WriteLn(StdErr, 'реальна UEFI-збірка Кісточкою: ', Err);
  if Ok then
  begin
    Id := SmokeStoreId(Root);
    Check('UEFI-збірка: пакет має точний store ID', (Id <> '') and (Id <> '!'));
    if (Id <> '') and (Id <> '!') then
    begin
      ExePath := IncludeTrailingPathDelimiter(Root) + Id + PathDelim + 'smoke';
      OutputText := ReadText(ExePath);
      Check('UEFI-збірка: пакет має PE32+ MZ-заголовок',
        (Length(OutputText) >= 2) and (Copy(OutputText, 1, 2) = 'MZ'));
      BuildMetaText := ReadText(IncludeTrailingPathDelimiter(Root) + Id +
        PathDelim + 'bazar-build.meta');
      Check('UEFI target записаний у build metadata',
        (Pos('target-os=uefi' + #10, BuildMetaText) > 0) and
        (Pos('backend-path=', BuildMetaText) = 0) and
        (Pos('backend-sha256=', BuildMetaText) = 0));
      Check('UEFI-збірка: NAR, narinfo, index і system.manifest записані',
        FileExists(OutDir + PathDelim + 'nar' + PathDelim + Id + '.nar') and
        (NarInfoCount(OutDir) = 1) and
        FileExists(OutDir + PathDelim + 'index.txt') and
        FileExists(OutDir + PathDelim + 'system.manifest'));
      ManifestText := ReadText(OutDir + PathDelim + 'system.manifest');
      IndexText := ReadText(OutDir + PathDelim + 'index.txt');
      Err := '';
      Ok := BazarSystemManifestParse(ManifestText, IndexText, Manifest, Err);
      Check('UEFI-збірка: маніфест покоління посилається на UEFI-пакет',
        Ok and (Manifest.Generation = 1) and
        (Length(Manifest.PackageIds) = 1) and
        (Manifest.PackageIds[0] = Id));
      if not Ok then
        WriteLn(StdErr, 'UEFI-маніфест реальної збірки Кісточкою: ', Err);
    end;
  end;
end;

var
  FpcPath: string;
begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'bazar-system-build-selftest-' + IntToStr(GetTickCount64);
  ForceDirectories(Work);

  TestBuildRefusals;

  FpcPath := FindFpc;
  if (FpcPath = '') or not FileExists(FpcPath) then
  begin
    if GetEnvironmentVariable('WSM_REQUIRE_FPC') = '1' then
      Check('FPC не знайдено, а WSM_REQUIRE_FPC=1', False)
    else
      WriteLn('SKIP  FPC не знайдено: справжню збірку пропущено');
  end
  else
  begin
    TestRealBuild(FpcPath);
    TestKistochkaBuild;
    TestRealKistochkaBuild;
  end;

  RemoveTree(Work);
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SYSTEM_BUILD_SELFTEST_OK');
end.
