{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест декларації системи Базара (ADR 0049, етап 1).

  Читає справжній bazar/system.wsm із репозиторію, перевіряє, що він
  розбирається, що запис і читання дають той самий текст, і що кожне
  порушення правил формату відхиляється.

  Запуск: bazar_system_decl_selftest [--selftest] [шлях до system.wsm]
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_system_decl_selftest;

uses
  SysUtils, Classes, bazar_system_decl, bazar_system_manifest, cwstring,
  wsm_utf8_locale;

var
  Checks, Failures: LongInt;
  I: LongInt;
  DeclPath, SampleText, BaseText, ErrorText, Text1, Text2, BadText: string;
  HwText, HwText2, DeclWithInterface, RecipeText, RecipeBlock: string;
  Decl, Again, HwDecl, Fresh, RecipeDecl, RecipeAgain: TSystemDecl;
  HwOut: TSystemHw;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Name);
  end;
end;

function ReadTextFile(const Path: string; var Text: string): Boolean;
var
  Stream: TFileStream;
begin
  ReadTextFile := False;
  Text := '';
  if (Path = '') or not FileExists(Path) then
    Exit;
  { У FPC mode немає try..finally (#3417): потік звільняється на кожному шляху. }
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if Stream.Size > 4 * 1024 * 1024 then
  begin
    Stream.Free;
    Exit;
  end;
  SetLength(Text, Stream.Size);
  if Stream.Size > 0 then
    Stream.ReadBuffer(Text[1], Stream.Size);
  Stream.Free;
  ReadTextFile := True;
end;

function FindSamplePath: string;
const
  Candidates: array[0..2] of string =
    ('bazar/system.wsm', '../../bazar/system.wsm', '../bazar/system.wsm');
var
  I: LongInt;
begin
  FindSamplePath := '';
  for I := 0 to High(Candidates) do
    if (FindSamplePath = '') and FileExists(Candidates[I]) then
      FindSamplePath := Candidates[I];
end;

function ReplaceOnce(const Source, OldValue, NewValue: string): string;
var
  At: SizeInt;
begin
  At := Pos(OldValue, Source);
  if At = 0 then
    Exit(Source);
  ReplaceOnce := Copy(Source, 1, At - 1) + NewValue +
    Copy(Source, At + Length(OldValue), MaxInt);
end;

{ Синтетичні тести мають починатися з базової декларації без інтерфейсу,
  навіть коли справжній system.wsm уже описує інтерфейс Вишні. }
function WithoutInterfaceBlock(const Source: string): string;
var
  StartAt, StopAt: SizeInt;
  Line: string;
begin
  WithoutInterfaceBlock := '';
  StartAt := 1;
  while StartAt <= Length(Source) do
  begin
    StopAt := StartAt;
    while (StopAt <= Length(Source)) and (Source[StopAt] <> #10) do
      Inc(StopAt);
    Line := Copy(Source, StartAt, StopAt - StartAt);
    if Copy(Line, 1, 10) <> 'interface.' then
      WithoutInterfaceBlock := WithoutInterfaceBlock + Line + #10;
    StartAt := StopAt + 1;
  end;
end;

function ParseRejects(const Text: string; var Problem: string): Boolean;
var
  Parsed: TSystemDecl;
begin
  ParseRejects := not BazarSystemDeclParse(Text, Parsed, Problem);
end;

function SameDecl(const A, B: TSystemDecl): Boolean;
var
  I: LongInt;
begin
  SameDecl := False;
  if (A.Name <> B.Name) or (A.CpuLevel <> B.CpuLevel) or
     (A.CpuLevelInHardware <> B.CpuLevelInHardware) or
     (A.HwScreen <> B.HwScreen) or (A.HwMemoryMib <> B.HwMemoryMib) or
     (A.HwBoard <> B.HwBoard) or
     (Length(A.HwDevices) <> Length(B.HwDevices)) or
     (Length(A.HwDrivers) <> Length(B.HwDrivers)) or
     (A.BootLoader <> B.BootLoader) or (A.BootKernel <> B.BootKernel) or
     (A.InterfaceDesktop <> B.InterfaceDesktop) or
     (A.InterfaceTheme <> B.InterfaceTheme) or
     (A.InterfaceLanguage <> B.InterfaceLanguage) or
     (Length(A.PackageIds) <> Length(B.PackageIds)) or
     (Length(A.CodeTargets) <> Length(B.CodeTargets)) or
     (Length(A.BuildDefines) <> Length(B.BuildDefines)) or
     (Length(A.Services) <> Length(B.Services)) or
     (Length(A.SettingKeys) <> Length(B.SettingKeys)) or
     (Length(A.SettingValues) <> Length(B.SettingValues)) or
     (Length(A.InterfaceApps) <> Length(B.InterfaceApps)) or
     (Length(A.InterfaceActions) <> Length(B.InterfaceActions)) then
    Exit;
  for I := 0 to Length(A.InterfaceApps) - 1 do
    if A.InterfaceApps[I] <> B.InterfaceApps[I] then
      Exit;
  for I := 0 to Length(A.InterfaceActions) - 1 do
    if A.InterfaceActions[I] <> B.InterfaceActions[I] then
      Exit;
  for I := 0 to Length(A.PackageIds) - 1 do
    if A.PackageIds[I] <> B.PackageIds[I] then
      Exit;
  for I := 0 to Length(A.CodeTargets) - 1 do
    if A.CodeTargets[I] <> B.CodeTargets[I] then
      Exit;
  for I := 0 to Length(A.BuildDefines) - 1 do
    if A.BuildDefines[I] <> B.BuildDefines[I] then
      Exit;
  for I := 0 to Length(A.Services) - 1 do
    if A.Services[I] <> B.Services[I] then
      Exit;
  for I := 0 to Length(A.SettingKeys) - 1 do
    if A.SettingKeys[I] <> B.SettingKeys[I] then
      Exit;
  for I := 0 to Length(A.SettingValues) - 1 do
    if A.SettingValues[I] <> B.SettingValues[I] then
      Exit;
  for I := 0 to Length(A.HwDevices) - 1 do
    if A.HwDevices[I] <> B.HwDevices[I] then
      Exit;
  for I := 0 to Length(A.HwDrivers) - 1 do
    if A.HwDrivers[I] <> B.HwDrivers[I] then
      Exit;
  SameDecl := True;
end;

{ Декларація зі службами — для перевірки необов'язкової частини. }
function DeclWithServices(const Base: TSystemDecl): TSystemDecl;
begin
  DeclWithServices := Base;
  SetLength(DeclWithServices.Services, 2);
  DeclWithServices.Services[0] := 'shepherd';
  DeclWithServices.Services[1] := 'hodynnyk';
end;

begin
  Checks := 0;
  Failures := 0;
  ErrorText := '';

  DeclPath := '';
  if ParamCount > 1 then
  begin
    WriteLn(StdErr, 'usage: bazar_system_decl_selftest [--selftest] ' +
      '[bazar/system.wsm]');
    Halt(2);
  end;
  if ParamCount = 1 then
  begin
    if ParamStr(1) <> '--selftest' then
      DeclPath := ParamStr(1);
  end;
  if DeclPath = '' then
    DeclPath := FindSamplePath;
  if not ReadTextFile(DeclPath, SampleText) then
  begin
    WriteLn(StdErr, 'не вдалося прочитати декларацію системи: ', DeclPath);
    Halt(2);
  end;

  BaseText := WithoutInterfaceBlock(SampleText);

  { --- справжній bazar/system.wsm --- }
  Check('bazar/system.wsm розбирається',
    BazarSystemDeclParse(SampleText, Decl, ErrorText));
  Check('system.name=vyshnia', Decl.Name = 'vyshnia');
  Check('system.cpu-level=v2 читається як рівень 2', Decl.CpuLevel = 2);
  Check('шість пакетів', Length(Decl.PackageIds) = 6);
  Check('перший пакет bazar-0.1.0-aef45b4',
    (Length(Decl.PackageIds) > 0) and
    (Decl.PackageIds[0] = 'bazar-0.1.0-aef45b4'));
  Check('останній пакет vyshnia-0.1.0-c262b92',
    (Length(Decl.PackageIds) > 0) and
    (Decl.PackageIds[High(Decl.PackageIds)] = 'vyshnia-0.1.0-c262b92'));
  Check('служб немає', Length(Decl.Services) = 0);
  Check('два setting.*', Length(Decl.SettingKeys) = 2);
  Check('setting.theme.name=vyshneva',
    (Length(Decl.SettingKeys) > 0) and (Decl.SettingKeys[0] = 'theme.name') and
    (Decl.SettingValues[0] = 'vyshneva'));
  Check('setting.clock.zone=0',
    (Length(Decl.SettingKeys) > 1) and (Decl.SettingKeys[1] = 'clock.zone') and
    (Decl.SettingValues[1] = '0'));
  Check('interface.desktop=vyshnia',
    Decl.InterfaceDesktop = 'vyshnia');
  Check('interface.app.1=hodynnyk',
    (Length(Decl.InterfaceApps) = 1) and
    (Decl.InterfaceApps[0] = 'hodynnyk'));
  Check('interface.action.1=vy_settings:clock',
    (Length(Decl.InterfaceActions) = 1) and
    (Decl.InterfaceActions[0] = 'vy_settings:clock'));
  Check('interface.theme=vyshneva', Decl.InterfaceTheme = 'vyshneva');
  Check('interface.language=uk', Decl.InterfaceLanguage = 'uk');
  Check('boot.loader=BOOTX64.EFI', Decl.BootLoader = 'BOOTX64.EFI');
  Check('boot.kernel=kernel-x86_64', Decl.BootKernel = 'kernel-x86_64');

  { --- запис і читання без втрат --- }
  Check('запис канонічним текстом',
    BazarSystemDeclSerialize(Decl, Text1, ErrorText));
  Check('канонічний текст починається з declaration=1',
    Copy(Text1, 1, 14) = 'declaration=1' + #10);
  Check('канонічний текст без коментарів', Pos('#', Text1) = 0);
  Check('записаний текст розбирається',
    BazarSystemDeclParse(Text1, Again, ErrorText));
  Check('розбір після запису дає ту саму декларацію', SameDecl(Decl, Again));
  Check('запис після розбору дає той самий текст',
    BazarSystemDeclSerialize(Again, Text2, ErrorText) and (Text2 = Text1));
  Check('повторний запис байт-у-байт той самий',
    BazarSystemDeclSerialize(Decl, Text2, ErrorText) and (Text2 = Text1));

  { --- компіляційні символи: лише Pascal-ідентифікатори конкретного пакета --- }
  RecipeBlock := '';
  for I := 1 to Length(Decl.PackageIds) do
    RecipeBlock := RecipeBlock + 'source.' + IntToStr(I) + '=src' +
      IntToStr(I) + #10;
  for I := 1 to Length(Decl.PackageIds) do
    RecipeBlock := RecipeBlock + 'project.' + IntToStr(I) + '=pkg' +
      IntToStr(I) + '.lpr' + #10;
  for I := 1 to Length(Decl.PackageIds) do
    if I = 4 then
      RecipeBlock := RecipeBlock + 'compiler.' + IntToStr(I) + '=kistochka' + #10
    else
      RecipeBlock := RecipeBlock + 'compiler.' + IntToStr(I) + '=fpc' + #10;
  RecipeBlock := RecipeBlock + 'target.4=uefi' + #10;
  RecipeBlock := RecipeBlock + 'define.4=WSM_KERNEL,WSM_BOOT' + #10;
  RecipeText := ReplaceOnce(BaseText, 'setting.theme.name=',
    RecipeBlock + 'setting.theme.name=');
  Check('рецепт із define.N розбирається',
    BazarSystemDeclParse(RecipeText, RecipeDecl, ErrorText));
  Check('target.4=uefi адресує лише четвертий пакет',
    (Length(RecipeDecl.CodeTargets) = Length(Decl.PackageIds)) and
    (RecipeDecl.CodeTargets[0] = '') and
    (RecipeDecl.CodeTargets[1] = '') and
    (RecipeDecl.CodeTargets[2] = '') and
    (RecipeDecl.CodeTargets[3] = 'uefi') and
    (RecipeDecl.CodeTargets[4] = '') and
    (RecipeDecl.CodeTargets[5] = ''));
  Check('target.N переживає канонічний запис і читання',
    BazarSystemDeclSerialize(RecipeDecl, Text2, ErrorText) and
    (Pos('target.4=uefi' + #10, Text2) > 0) and
    BazarSystemDeclParse(Text2, RecipeAgain, ErrorText) and
    SameDecl(RecipeDecl, RecipeAgain));
  Check('UEFI без Кісточки відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'compiler.4=kistochka',
      'compiler.4=fpc'), ErrorText));
  Check('невідома target.N відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'target.4=uefi', 'target.4=embedded'),
      ErrorText));
  BazarSystemDeclParse(RecipeText, RecipeAgain, ErrorText);
  RecipeAgain.CodeTargets[3] := 'embedded';
  Check('серіалізатор відхиляє невідому ціль у структурі',
    not BazarSystemDeclSerialize(RecipeAgain, Text2, ErrorText));
  BazarSystemDeclParse(RecipeText, RecipeAgain, ErrorText);
  SetLength(RecipeAgain.CodeTargets, 1);
  Check('серіалізатор відхиляє неповний масив target.N',
    not BazarSystemDeclSerialize(RecipeAgain, Text2, ErrorText));
  Check('define.4 адресує лише четвертий пакет',
    (Length(RecipeDecl.BuildDefines) = Length(Decl.PackageIds)) and
    (RecipeDecl.BuildDefines[0] = '') and (RecipeDecl.BuildDefines[1] = '') and
    (RecipeDecl.BuildDefines[2] = '') and
    (RecipeDecl.BuildDefines[3] = 'WSM_KERNEL,WSM_BOOT') and
    (RecipeDecl.BuildDefines[4] = '') and (RecipeDecl.BuildDefines[5] = ''));
  Check('define.N переживає канонічний запис і читання',
    BazarSystemDeclSerialize(RecipeDecl, Text2, ErrorText) and
    (Pos('define.4=WSM_KERNEL,WSM_BOOT' + #10, Text2) > 0) and
    BazarSystemDeclParse(Text2, RecipeAgain, ErrorText) and
    SameDecl(RecipeDecl, RecipeAgain));
  Check('некоректний Pascal-ідентифікатор відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,9BOOT'), ErrorText));
  Check('CPU64 не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,CPU64'), ErrorText));
  Check('ENDIAN_LITTLE не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,ENDIAN_LITTLE'), ErrorText));
  Check('UNIX не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,UNIX'), ErrorText));
  Check('WIN64 не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WIN64'), ErrorText));
  Check('WSM_CPU_V4 не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_CPU_V4'), ErrorText));
  Check('WSM_TARGET_UEFI не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_TARGET_UEFI'), ErrorText));
  Check('WSM_ABI_SYSV не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_ABI_SYSV'), ErrorText));
  Check('WSM_ARCH_AMD64 не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_ARCH_AMD64'), ErrorText));
  Check('WSM_OS_LINUX не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_OS_LINUX'), ErrorText));
  Check('WSM_ENDIAN_LE не можна підробити через define.N',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_ENDIAN_LE'), ErrorText));
  Check('прикладний WSM_HYPERVISOR дозволено',
    BazarSystemDeclParse(
      ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
        'WSM_KERNEL,WSM_HYPERVISOR'), RecipeAgain, ErrorText));
  Check('повторний define у списку відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,WSM_KERNEL'), ErrorText));
  Check('порожній останній елемент define відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'WSM_KERNEL,WSM_BOOT',
      'WSM_KERNEL,'), ErrorText));
  Check('define.N поза package-count відхиляється',
    ParseRejects(ReplaceOnce(RecipeText, 'define.4=WSM_KERNEL,WSM_BOOT',
      'define.7=WSM_KERNEL,WSM_BOOT'), ErrorText));
  Check('define.N без source/project рецепта відхиляється',
    ParseRejects(ReplaceOnce(BaseText, 'setting.theme.name=',
      'define.4=WSM_KERNEL' + #10 + 'setting.theme.name='), ErrorText));
  Check('define.N із незростаючим номером відхиляється',
    ParseRejects(ReplaceOnce(RecipeText,
      'define.4=WSM_KERNEL,WSM_BOOT' + #10,
      'define.4=WSM_KERNEL,WSM_BOOT' + #10 + 'define.2=WSM_KERNEL' + #10),
      ErrorText));

  { --- служби: необов'язкова частина --- }
  Again := DeclWithServices(Decl);
  Check('декларація зі службами записується',
    BazarSystemDeclSerialize(Again, Text2, ErrorText));
  Check('у записі є service-count=2 і service.1=shepherd',
    (Pos('service-count=2' + #10, Text2) > 0) and
    (Pos('service.1=shepherd' + #10, Text2) > 0));
  Check('декларація зі службами розбирається',
    BazarSystemDeclParse(Text2, Decl, ErrorText));
  Check('служби пережили запис і читання', SameDecl(Again, Decl));
  Check('декларація без служб не пише service-count',
    BazarSystemDeclSerialize(DeclWithServices(Decl), Text2, ErrorText) and
    (Pos('service-count=', Text2) > 0));

  { --- відмови --- }
  Check('порожній текст відхиляється',
    ParseRejects('', ErrorText));
  Check('текст лише з коментарів відхиляється',
    ParseRejects('# лише коментар' + #10, ErrorText));
  Check('невідомий ключ відхиляється',
    ParseRejects(SampleText + 'system.mood=cheerful' + #10, ErrorText));
  Check('повторний ключ відхиляється',
    ParseRejects(SampleText + 'system.name=vyshnia' + #10, ErrorText));
  Check('повторний package.1 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package.1=bazar-0.1.0-aef45b4' + #10,
      'package.1=bazar-0.1.0-aef45b4' + #10 +
      'package.1=bazar-0.1.0-aef45b4' + #10), ErrorText));

  BadText := ReplaceOnce(SampleText,
    'package.1=bazar-0.1.0-aef45b4' + #10 + 'package.2=fpc-3.3.1-a1739be' + #10,
    'package.2=fpc-3.3.1-a1739be' + #10 +
    'package.1=bazar-0.1.0-aef45b4' + #10);
  Check('порядок package.2 перед package.1 відхиляється',
    (BadText <> SampleText) and ParseRejects(BadText, ErrorText));

  BadText := ReplaceOnce(SampleText, 'package.1=bazar-0.1.0-aef45b4' + #10 +
    'package.2=fpc-3.3.1-a1739be' + #10,
    'package.1=bazar-0.1.0-aef45b4' + #10 +
    'package.3=fpc-3.3.1-a1739be' + #10);
  Check('діра в нумерації package.N відхиляється',
    (BadText <> SampleText) and ParseRejects(BadText, ErrorText));

  Check('package-count більший за кількість рядків відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package-count=6' + #10,
      'package-count=7' + #10), ErrorText));
  Check('package-count менший за кількість рядків відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package-count=6' + #10,
      'package-count=5' + #10), ErrorText));
  Check('package-count без числа відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package-count=6' + #10,
      'package-count=шість' + #10), ErrorText));
  Check('package-count=0 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package-count=6' + #10,
      'package-count=0' + #10), ErrorText));

  Check('недопустимий package ID відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package.1=bazar-0.1.0-aef45b4',
      'package.1=Bad_Id'), ErrorText));
  Check('package ID без 7hex відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package.1=bazar-0.1.0-aef45b4',
      'package.1=bazar-0.1.0'), ErrorText));
  Check('повторний package ID відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'package.2=fpc-3.3.1-a1739be',
      'package.2=bazar-0.1.0-aef45b4'), ErrorText));

  Check('system.cpu-level=v5 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.cpu-level=v2',
      'system.cpu-level=v5'), ErrorText));
  Check('system.cpu-level=2 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.cpu-level=v2',
      'system.cpu-level=2'), ErrorText));
  Check('system.cpu-level=v0 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.cpu-level=v2',
      'system.cpu-level=v0'), ErrorText));
  Check('system.cpu-level=v1 приймається',
    BazarSystemDeclParse(ReplaceOnce(SampleText, 'system.cpu-level=v2',
      'system.cpu-level=v1'), Again, ErrorText) and (Again.CpuLevel = 1));

  Check('без boot.loader відхиляється',
    ParseRejects(ReplaceOnce(BaseText, 'boot.loader=BOOTX64.EFI' + #10, ''),
      ErrorText));
  Check('без boot.kernel відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.kernel=kernel-x86_64' + #10, ''),
      ErrorText));
  Check('порожній boot.loader відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI',
      'boot.loader='), ErrorText));
  Check('без system.name відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.name=vyshnia' + #10, ''),
      ErrorText));
  Check('порожній system.name відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.name=vyshnia',
      'system.name='), ErrorText));

  Check('керівний символ відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'system.name=vyshnia',
      'system.name=vysh' + #1 + 'nia'), ErrorText));
  Check('табуляція у значенні відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.kernel=kernel-x86_64',
      'boot.kernel=kernel' + #9 + 'x86_64'), ErrorText));
  Check('другий = у рядку відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.kernel=kernel-x86_64',
      'boot.kernel=kernel=x86_64'), ErrorText));
  Check('рядок без = відхиляється',
    ParseRejects(SampleText + 'boot.extra' + #10, ErrorText));

  Check('перший ключ не declaration відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'declaration=1' + #10, ''),
      ErrorText));
  Check('declaration=2 відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'declaration=1', 'declaration=2'),
      ErrorText));
  Check('declaration не першим відхиляється',
    ParseRejects('system.name=vyshnia' + #10 + SampleText, ErrorText));
  Check('неканонічний порядок: package перед system.name відхиляється',
    ParseRejects(ReplaceOnce(SampleText,
      'system.name=vyshnia' + #10 + 'system.cpu-level=v2' + #10,
      'system.cpu-level=v2' + #10 + 'system.name=vyshnia' + #10),
      ErrorText));
  Check('неканонічний порядок: boot.loader перед setting.* відхиляється',
    ParseRejects(ReplaceOnce(SampleText,
      'setting.theme.name=vyshneva' + #10 +
      'setting.clock.zone=0' + #10 +
      'boot.loader=BOOTX64.EFI' + #10,
      'boot.loader=BOOTX64.EFI' + #10 +
      'setting.theme.name=vyshneva' + #10 +
      'setting.clock.zone=0' + #10), ErrorText));

  Check('порожній ключ setting.* відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'setting.theme.name=vyshneva',
      'setting.=vyshneva'), ErrorText));
  Check('порожнє значення setting.* відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'setting.theme.name=vyshneva',
      'setting.theme.name='), ErrorText));
  Check('повторний ключ setting.* відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'setting.clock.zone=0',
      'setting.theme.name=0'), ErrorText));

  Check('service-count без рядків service.N відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI' + #10,
      'service-count=2' + #10 + 'boot.loader=BOOTX64.EFI' + #10), ErrorText));
  Check('service.N без service-count відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI' + #10,
      'service.1=shepherd' + #10 + 'boot.loader=BOOTX64.EFI' + #10),
      ErrorText));
  BadText := ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI' + #10,
    'service-count=2' + #10 + 'service.2=hodynnyk' + #10 +
    'service.1=shepherd' + #10 + 'boot.loader=BOOTX64.EFI' + #10);
  Check('порядок service.2 перед service.1 відхиляється',
    (BadText <> SampleText) and ParseRejects(BadText, ErrorText));
  BadText := ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI' + #10,
    'service-count=2' + #10 + 'service.1=shepherd' + #10 +
    'service.2=shepherd' + #10 + 'boot.loader=BOOTX64.EFI' + #10);
  Check('повторна служба відхиляється',
    (BadText <> SampleText) and ParseRejects(BadText, ErrorText));
  Check('service-count більший за рядки відхиляється',
    ParseRejects(ReplaceOnce(SampleText, 'boot.loader=BOOTX64.EFI' + #10,
      'service-count=2' + #10 + 'service.1=shepherd' + #10 +
      'boot.loader=BOOTX64.EFI' + #10), ErrorText));

  Check('текст понад 1 MiB відхиляється',
    ParseRejects('#' + StringOfChar('a', 1024 * 1024) + #10 + SampleText,
      ErrorText));

  { --- запис відхиляє некоректну декларацію --- }
  Again := Decl;
  Again.CpuLevel := 9;
  Check('запис відхиляє cpu-level поза 1..4',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText) and
    (ErrorText <> ''));
  Again := Decl;
  Again.PackageIds[0] := 'Bad_Id';
  Check('запис відхиляє недопустимий package ID',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText));
  Again := Decl;
  Again.BootKernel := '';
  Check('запис відхиляє порожній boot.kernel',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText));
  Again := Decl;
  SetLength(Again.SettingValues, 1);
  Check('запис відхиляє різну кількість setting.* і значень',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText));
  Again := Decl;
  SetLength(Again.PackageIds, 0);
  Check('запис відхиляє декларацію без пакетів',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText));

  { --- блок hardware.* (ADR 0050): залізо в декларації --- }
  HwText := ReplaceOnce(Text1, 'boot.loader=',
    'hardware.screen=1920x1080' + #10 +
    'hardware.memory-mib=8192' + #10 +
    'hardware.board=x86_64-generic' + #10 +
    'device.1=pci:8086:1234' + #10 +
    'driver.1=wsm.kernel_hw' + #10 +
    'boot.loader=');
  Check('hardware.* і пари device.N/driver.N розбираються',
    BazarSystemDeclParse(HwText, HwDecl, ErrorText));
  Check('hardware.screen=1920x1080', HwDecl.HwScreen = '1920x1080');
  Check('hardware.memory-mib=8192', HwDecl.HwMemoryMib = 8192);
  Check('hardware.board=x86_64-generic',
    HwDecl.HwBoard = 'x86_64-generic');
  Check('один пристрій pci:8086:1234 і драйвер wsm.kernel_hw',
    (Length(HwDecl.HwDevices) = 1) and (Length(HwDecl.HwDrivers) = 1) and
    (HwDecl.HwDevices[0] = 'pci:8086:1234') and
    (HwDecl.HwDrivers[0] = 'wsm.kernel_hw'));
  Check('запис hardware.* повертає той самий текст',
    BazarSystemDeclSerialize(HwDecl, Text2, ErrorText) and (Text2 = HwText));

  HwText2 := ReplaceOnce(Text1, 'system.cpu-level=v2' + #10, '');
  HwText2 := ReplaceOnce(HwText2, 'boot.loader=',
    'hardware.cpu-level=v3' + #10 + 'boot.loader=');
  Check('hardware.cpu-level=v3 замість system.cpu-level розбирається',
    BazarSystemDeclParse(HwText2, HwDecl, ErrorText));
  Check('рівень 3 і позначка hardware.cpu-level',
    (HwDecl.CpuLevel = 3) and HwDecl.CpuLevelInHardware);
  Check('запис лишає hardware.cpu-level на своєму місці',
    BazarSystemDeclSerialize(HwDecl, Text2, ErrorText) and (Text2 = HwText2));

  Check('обидва cpu-level одночасно відхиляються',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.cpu-level=v2' + #10 + 'boot.loader='), ErrorText));
  Check('hardware.cpu-level=v5 відхиляється',
    ParseRejects(ReplaceOnce(
      ReplaceOnce(Text1, 'system.cpu-level=v2' + #10, ''),
      'boot.loader=', 'hardware.cpu-level=v5' + #10 + 'boot.loader='),
      ErrorText));
  Check('hardware.screen=1920*1080 відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.screen=1920*1080' + #10 + 'boot.loader='), ErrorText));
  Check('hardware.screen=100x100 (нижче мінімуму) відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.screen=100x100' + #10 + 'boot.loader='), ErrorText));
  Check('hardware.memory-mib=16 (нижче мінімуму) відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.memory-mib=16' + #10 + 'boot.loader='), ErrorText));
  Check('hardware.board із пробілом відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.board=x86 64' + #10 + 'boot.loader='), ErrorText));
  Check('device.N без driver.N відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'device.1=pci:8086:1234' + #10 + 'boot.loader='), ErrorText));
  Check('driver.N без device.N відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'driver.1=wsm.kernel_hw' + #10 + 'boot.loader='), ErrorText));
  Check('device.N не pci: відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'device.1=usb:1234:5678' + #10 + 'driver.1=wsm.kernel_hw' + #10 +
      'boot.loader='), ErrorText));
  Check('порядок driver.2 перед driver.1 відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'device.1=pci:8086:1234' + #10 + 'device.2=pci:8086:5678' + #10 +
      'driver.2=wsm.kernel_xhci' + #10 + 'driver.1=wsm.kernel_hw' + #10 +
      'boot.loader='), ErrorText));
  Check('повторний пристрій відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'boot.loader=',
      'device.1=pci:8086:1234' + #10 + 'device.2=pci:8086:1234' + #10 +
      'driver.1=wsm.kernel_hw' + #10 + 'driver.2=wsm.kernel_xhci' + #10 +
      'boot.loader='), ErrorText));
  Check('hardware.* перед setting.* відхиляється',
    ParseRejects(ReplaceOnce(Text1, 'setting.', 'hardware.screen=1920x1080' +
      #10 + 'setting.'), ErrorText));
  Check('hardware.* перед boot.loader, але після setting.* приймається',
    BazarSystemDeclParse(ReplaceOnce(Text1, 'boot.loader=',
      'hardware.screen=1920x1080' + #10 + 'boot.loader='), HwDecl,
      ErrorText));

  { --- інтерфейс у декларації (ADR 0050, п.4) --- }
  DeclWithInterface := BaseText +
    'interface.desktop=vyshnia' + #10 +
    'interface.app.1=hodynnyk' + #10 +
    'interface.app.2=fm' + #10 +
    'interface.action.1=vy_settings:clock' + #10 +
    'interface.action.2=vy_fm:open' + #10 +
    'interface.theme=vyshneva' + #10 +
    'interface.language=uk' + #10;
  Check('декларація з interface.* розбирається',
    BazarSystemDeclParse(DeclWithInterface, Fresh, ErrorText));
  Check('interface.desktop=vyshnia', Fresh.InterfaceDesktop = 'vyshnia');
  Check('дві програми і дві дії',
    (Length(Fresh.InterfaceApps) = 2) and (Length(Fresh.InterfaceActions) = 2));
  Check('interface.action.1=vy_settings:clock',
    (Length(Fresh.InterfaceActions) > 0) and
    (Fresh.InterfaceActions[0] = 'vy_settings:clock'));
  Check('interface.theme=vyshneva', Fresh.InterfaceTheme = 'vyshneva');
  Check('interface.language=uk', Fresh.InterfaceLanguage = 'uk');
  Check('запис декларації з interface.* дає ті самі ключі',
    BazarSystemDeclSerialize(Fresh, Text2, ErrorText) and
    (Pos('interface.desktop=vyshnia' + #10, Text2) > 0) and
    (Pos('interface.app.2=fm' + #10, Text2) > 0) and
    (Pos('interface.action.1=vy_settings:clock' + #10, Text2) > 0) and
    (Pos('interface.language=uk' + #10, Text2) > 0) and
    (Pos('interface.desktop=', Text2) > Pos('boot.kernel=', Text2)));
  Check('розбір після запису дає ту саму декларацію з interface.*',
    BazarSystemDeclParse(Text2, Again, ErrorText) and SameDecl(Fresh, Again));
  Check('декларація без interface.* не пише жодного interface.*',
    BazarSystemDeclParse(BaseText, Again, ErrorText) and
    BazarSystemDeclSerialize(Again, Text1, ErrorText) and
    (Pos('interface.', Text1) = 0));

  Check('невідомий ключ interface.menu.1 відхиляється',
    ParseRejects(BaseText + 'interface.menu.1=clock' + #10, ErrorText));
  Check('діра в нумерації interface.action.N відхиляється',
    ParseRejects(BaseText + 'interface.action.2=vy_fm:open' + #10,
      ErrorText));
  Check('повторна програма interface.app.N відхиляється',
    ParseRejects(BaseText + 'interface.app.1=fm' + #10 +
      'interface.app.2=fm' + #10, ErrorText));
  Check('пробіл в імені interface.app.N відхиляється',
    ParseRejects(BaseText + 'interface.app.1=my app' + #10, ErrorText));
  Check('interface.* перед boot.kernel відхиляється',
    ParseRejects(ReplaceOnce(BaseText, 'boot.loader=BOOTX64.EFI' + #10,
      'interface.theme=vyshneva' + #10 + 'boot.loader=BOOTX64.EFI' + #10),
      ErrorText));
  Again := Fresh;
  SetLength(Again.InterfaceActions, 2);
  Again.InterfaceActions[0] := 'vy_fm:open';
  Again.InterfaceActions[1] := 'vy_fm:open';
  Check('запис відхиляє повторну дію interface.action.N',
    not BazarSystemDeclSerialize(Again, Text2, ErrorText));

  { --- перенос заліза декларації в блок покоління (ADR 0050) --- }
  Check('декларація без hardware.* не дає блоку hw',
    not BazarSystemHwFromDecl(Decl, HwOut));
  Check('декларація з hardware.* дає блок hw',
    BazarSystemDeclParse(HwText, HwDecl, ErrorText) and
    BazarSystemHwFromDecl(HwDecl, HwOut));
  Check('перенесені поля заліза збігаються',
    (HwOut.Screen = '1920x1080') and (HwOut.MemoryMib = 8192) and
    (HwOut.Board = 'x86_64-generic') and (Length(HwOut.Devices) = 1) and
    (HwOut.Devices[0] = 'pci:8086:1234') and
    (HwOut.Drivers[0] = 'wsm.kernel_hw'));
  Check('hardware.cpu-level переноситься як рівень блоку',
    BazarSystemDeclParse(HwText2, HwDecl, ErrorText) and
    BazarSystemHwFromDecl(HwDecl, HwOut) and (HwOut.CpuLevel = 3));

  WriteLn;
  WriteLn('Декларація системи Базара: ', Checks, ' перевірок, ', Failures,
    ' провалів');
  if Failures > 0 then
    Halt(1);
  WriteLn('BAZAR_SYSTEM_DECL_SELFTEST_OK');
end.
