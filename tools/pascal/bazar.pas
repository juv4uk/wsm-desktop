{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{
  bazar: простий пакетний менеджер. Сховище /bazar, пакет це папка, у дорозі це архів NAR.
  Зроблений на честь Олександра Буханського й натхненний DeepStyle (docs/HISTORY-DEEPSTYLE.md).

    bazar install ПАКЕТ.nar [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]
                  [--narinfo ФАЙЛ] [--trusted-keys ТЕКА] [--require-signature]
    bazar install --variants ТЕКА --cpu-level v1..v4 ІМ'Я-ВЕРСІЯ [--root ПАПКА]
    bazar list [--root ПАПКА]                            показати встановлене
    bazar remove ІМ'Я-ВЕРСІЯ-7HEX [--root ПАПКА]          видалити встановлене
    bazar check  ПАПКА [--archive ПАКЕТ.nar]              перевірити пакет
    bazar pack   ПАПКА ФАЙЛ.nar                          запакувати папку
    bazar unpack ФАЙЛ.nar ПАПКА                          розпакувати в нову папку
    bazar test                                           самоперевірка у тимчасовій папці
    bazar system manifest|build|verify|verify-hw|switch|rollback|current|profile|config
    bazar system image КЕШ ОБРАЗ --identity РЯДОК --firmware uefi|bios --cpu-level v1..v4
                  --disk-mib N [--cpuinfo ФАЙЛ] [--meminfo ФАЙЛ]
                  [--plan-only | --consent ДАЙДЖЕСТ --loader ПУТЬ --kernel ПУТЬ]
                                                         план і образ із system.manifest

  system image бере пакети лише з system.manifest у теці кешу (ADR 0049, #3530), а не зі
  свого списку. З --plan-only друкує план, digest і токен згоди й нічого не пише; з --consent
  будує той самий план, звіряє згоду і пише образ (wsm_install_system). Наявний файл, пристрій,
  хибний digest, пакет без narinfo - відмова з причиною і жодного запису.

  Пакет ставиться в ПАПКА/ім'я-версія-хеш, де ім'я-версія це ім'я файла без .nar, а хеш це
  перші 7 hex SHA-256 архіву (як скорочений хеш у git). Той самий архів завжди дає ту саму
  папку; повторне встановлення нічого не міняє. Сховище за замовчуванням /bazar, змінюється
  змінною BAZAR_ROOT або ключем --root. --hash ХЕШ (щонайменше 7 hex) відмовить, якщо хеш
  архіву інший: так перевіряють архів проти запису в кеші.

  У package.card формат card=2 дозволяє needs.N=<ім'я-версія-7hex> і hw=v1..v4.
  Відсутнє hw (зокрема у card=1) означає базовий клас x86-64-v1.
  --cpu-level передає рівень зі знімка wsm.cpu; --variants вибирає max(hw) <= cpu.
  У теці варіантів кожен .nar мусить мати package.card з однаковим ім'ям і версією;
  відповідний .narinfo можна покласти поруч під тим самим basename.
  Оскільки package.card входить до NAR, апаратний клас автоматично входить до SHA-256 і ID.
  install перевіряє весь
  граф точних залежностей до публікації; check повідомляє відсутні або циклічні залежності.
  Перед читанням package.card команда check звіряє NAR-хеш самого каталогу з його ID.
  З --archive вона додатково звіряє повний SHA-256 каталогу з оригінальним NAR.
  Залежності мають бути вже встановлені в тому самому --root; розв'язувача версій і мережі нема.
  Кожна залежність повторно пакується в NAR і звіряється з 7-hex префіксом каталогу.
  З --narinfo Bazar звіряє NarHash і NarSize з NAR до створення staging-каталогу.
  Якщо є Signature, вона обов'язково перевіряється ключем із --trusted-keys;
  сам ключ із підпису не додається до довіри. --require-signature відхиляє
  narinfo без підпису. Без --narinfo походження архіву не підтверджується.

  Програма це папка, у дорозі це архів тієї самої папки (ADR 0029). Архів не містить
  часових міток, власників і прав, окрім одного біта "виконуваний": та сама папка
  завжди дає ті самі байти, тож хеш архіву однозначно називає вміст.

  Формат: рядки з 8-байтовою довжиною (little-endian) і доповненням нулями до кратності 8.
  Це той самий NAR, що читає й пише guix: guix hash -S nar і SHA-256 нашого архіву збігаються.

  Розпакування недовірливе: імена з "/", ".", ".." і порожні відхиляються, наявна папка
  призначення не перезаписується, пакет спершу розпаковується в тимчасову папку поруч і лише
  потім перейменовується на місце, тож напіврозпакованого пакета в сховищі не буває.
}
program bazar;

{ Тут лише команди. Встановлення й сховище - bazar_manager, збірка з джерел -
  bazar_build, самоперевірка - bazar_selftest. }

uses
  SysUtils, Classes, bazar_nar, bazar_dependencies, bazar_narinfo, bazar_manager,
  bazar_build, bazar_system_manifest, bazar_system_generation, bazar_system_profile,
  bazar_system_config,
  bazar_system_build, bazar_install_plan, bazar_system_image,
  bazar_system_decl, bazar_system_hw, bazar_kistochka_build,
  bazar_hardware,
  bazar_system_interface,
  bazar_selftest, vy_card, cwstring,
  wsm_utf8_locale;

{ Помилка: у режимі fpc винятків немає, тож друкуємо повідомлення й виходимо. }
procedure Fail(const Msg: string);
begin
  WriteLn(StdErr, 'bazar: ', Msg);
  Halt(1);
end;

{ Крок запису образу: writer повідомляє назву кроку перед його виконанням. }
procedure ImageStep(const Step: string);
begin
  WriteLn(StdErr, 'образ: ', Step);
end;

procedure Usage;
begin
  WriteLn(StdErr, 'bazar install ПАКЕТ.nar [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]');
  WriteLn(StdErr, 'bazar install --variants ТЕКА ІМ''Я-ВЕРСІЯ [--cpu-level v1..v4] [--source ДЖЕРЕЛА --project ПРОЄКТ.pas] [--fpc КОМПІЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'bazar build ТЕКА_ДЖЕРЕЛ ПРОЄКТ.pas [--cpu-level v1..v4] [--fpc КОМПІЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'без --cpu-level береться спільний підтверджений ISA хоста, інакше v1; build: ціль визначає package.card');
  WriteLn(StdErr, '--fpc може вказати на Кісточку (kistochka): тоді збірка базова x86-64 (v1), профілю FPC немає');
  WriteLn(StdErr, 'bazar list [--trust] [--root ПАПКА] | bazar remove ІМ''Я-ВЕРСІЯ-7HEX [--root ПАПКА]');
  WriteLn(StdErr, 'bazar check ПАПКА [--archive ПАКЕТ.nar] | bazar pack ПАПКА ФАЙЛ.nar');
  WriteLn(StdErr, 'bazar unpack ФАЙЛ.nar ПАПКА | bazar gc --dry-run [--root ПАПКА]');
  WriteLn(StdErr, 'bazar test | bazar narinfo-test');
  WriteLn(StdErr, 'bazar hash nix-base32 SHA256HEX');
  WriteLn(StdErr, 'bazar system manifest ІНДЕКС --generation N [--previous M] [--system-dir КАТАЛОГ] [--config ФАЙЛ]');
  WriteLn(StdErr, 'bazar system config КАТАЛОГ (типові налаштування активного покоління)');
  WriteLn(StdErr, 'bazar system switch КАТАЛОГ --generation N | rollback КАТАЛОГ | current КАТАЛОГ');
  WriteLn(StdErr, 'bazar system verify МАНІФЕСТ ІНДЕКС');
  WriteLn(StdErr, 'bazar system verify-hw ДЕКЛАРАЦІЯ [--cpuinfo ФАЙЛ] [--meminfo ФАЙЛ] — ціль і пам''ять не вищі за факти машини');
  WriteLn(StdErr, 'bazar system interface ДЕКЛАРАЦІЯ|КАТАЛОГ — оголошений інтерфейс: desktop, app.N, action.N, theme, language');
  WriteLn(StdErr, 'bazar system profile КАТАЛОГ СХОВИЩЕ ПРОФІЛЬ — активувати покоління: симлінки на пакети');
  WriteLn(StdErr, 'bazar hardware probe [--root ПАПКА] [--hwreport ФАЙЛ]: профіль заліза у hardware.manifest');
  WriteLn(StdErr, '  --hwreport бере факти PCI зі збереженого звіту ядра (рядки WSM-HW pci); без нього — /sys');
  WriteLn(StdErr, 'bazar system build ДЕКЛАРАЦІЯ --root СХОВИЩЕ --out КЕШ [--generation N] [--previous M] [--fpc КОМПІЛЯТОР] [--kistochka КОМПІЛЯТОР] [--cpu-level v1..v4]');
  WriteLn(StdErr, '  compiler.N=kistochka у декларації бере --kistochka (або --fpc, якщо він указує на Кісточку)');
  WriteLn(StdErr, 'bazar system image КЕШ ОБРАЗ --identity РЯДОК --firmware uefi|bios --cpu-level v1..v4 --disk-mib N [--cpuinfo ФАЙЛ] [--meminfo ФАЙЛ]');
  WriteLn(StdErr, '  [--plan-only] | [--consent ДАЙДЖЕСТ --loader ПУТЬ --kernel ПУТЬ]: план і образ із system.manifest');
  Halt(2);
end;

{ Дістає значення ключа --name з параметрів і забирає його; повертає значення або порожній рядок. }
function TakeOption(const Key: string; var Args: TStringList): string;
var
  I: LongInt;
begin
  TakeOption := '';
  I := Args.IndexOf(Key);
  if I < 0 then
    Exit;
  if I + 1 >= Args.Count then
    Fail('після ' + Key + ' немає значення');
  TakeOption := Args[I + 1];
  Args.Delete(I + 1);
  Args.Delete(I);
end;

var
  F: TFileStream;
  Args: TStringList;
  I: LongInt;
  Root, Hash, Nix32Hash, Archive, Dest, Missing, Cycle, Problem, PackageId: string;
  GcReport, GcError: string;
  NarInfoPath, TrustedKeysDir, SignerKeyName, SignerKeyFingerprint: string;
  CpuLevelText, VariantsDir: string;
  CpuLevel, SelectedLevel: Byte;
  HasArchive, HasNarInfo, HasTrustedKeys, RequireSignature: Boolean;
  HasCpuLevel, HasVariants, HasTrust, HasDryRun, HasHash, HasRoot: Boolean;
  FpcPath, SourceDir, ProjectFile, HostNote: string;
  HasFpc, HasSource, HasProject, BuiltLocally, HostConfirmed: Boolean;
  KistochkaPath: string;
  HasKistochka: Boolean;
  BuiltLevel: Byte;
  HasGeneration: Boolean;
  GenerationText, PreviousText, SystemIndexPath, SystemDirText: string;
  SystemManifestText, SystemError: string;
  HasConfig: Boolean;
  ConfigPath, ConfigDeclarationText, ConfigDefaultsText: string;
  SystemConfig: TSystemConfig;
  Gen, PrevGen: QWord;
  IndexFile, ManifestFile: TStringList;
  SysManifest: TSystemManifest;
  OutDir: string;
  HasOut, IsSystemBuild: Boolean;
  CpuInfoPath, CpuInfoText, MemInfoPath, MemInfoText: string;
  TotalMib: LongInt;
  DeclFile, CpuInfoFile, MemInfoFile: TStringList;
  SysDecl: TSystemDecl;
  HardwareSources: THardwareSources;
  HwProfile: THardwareProfile;
  HwReportPath, HardwarePath: string;
  HasHwReport: Boolean;
  InterfaceEntries: TSystemInterfaceEntries;
  InterfaceI: LongInt;
  ConfirmedLevel: Byte;
  SystemCpuLevel: Byte;
  FirmwareText, IdentityText, DiskMibText, ConsentText: string;
  ImageLoaderPath, ImageKernelPath: string;
  HasFirmware, HasIdentity, HasDiskMib, HasConsent, HasLoader, HasKernel: Boolean;
  HasHwConfirmed, HasPlanOnly: Boolean;
  DiskMib: LongInt;
  ImageTarget: TSystemImageTarget;
  ImagePlan: TInstallPlan;
begin
  if ParamCount < 1 then
    Usage;
  Args := TStringList.Create;
    for I := 2 to ParamCount do
      Args.Add(ParamStr(I));
      { bazar system build - команда з двох слів: system і build. }
      IsSystemBuild := (ParamStr(1) = 'system') and (ParamCount >= 2) and
        (ParamStr(2) = 'build');
      Root := GetEnvironmentVariable('BAZAR_ROOT');
      if Root = '' then
        Root := '/bazar';
      HasRoot := Args.IndexOf('--root') >= 0;
      Root := TakeOption('--root', Args);
      if HasRoot and (Root = '') then
        Fail('після --root немає шляху');
      if not HasRoot then
      begin
        Root := GetEnvironmentVariable('BAZAR_ROOT');
        if Root = '' then
          Root := '/bazar';
      end;
      HasHash := Args.IndexOf('--hash') >= 0;
      Hash := TakeOption('--hash', Args);
      HasCpuLevel := Args.IndexOf('--cpu-level') >= 0;
      CpuLevelText := TakeOption('--cpu-level', Args);
      CpuLevel := 1;
      if HasCpuLevel and not CardHardwareLevelParse(CpuLevelText, CpuLevel) then
        Fail('--cpu-level має бути v1, v2, v3 або v4');
      HasFpc := Args.IndexOf('--fpc') >= 0;
      FpcPath := TakeOption('--fpc', Args);
      if HasFpc and (FpcPath = '') then
        Fail('після --fpc немає шляху до компілятора');
      HasKistochka := Args.IndexOf('--kistochka') >= 0;
      KistochkaPath := TakeOption('--kistochka', Args);
      if HasKistochka and (KistochkaPath = '') then
        Fail('після --kistochka немає шляху до компілятора');
      HasOut := Args.IndexOf('--out') >= 0;
      OutDir := TakeOption('--out', Args);
      CpuInfoPath := TakeOption('--cpuinfo', Args);
      HasHwReport := Args.IndexOf('--hwreport') >= 0;
      HwReportPath := TakeOption('--hwreport', Args);
      if HasHwReport and (HwReportPath = '') then
        Fail('після --hwreport немає шляху до звіту ядра');
      if HasHwReport and (ParamStr(1) <> 'hardware') then
        Usage;
      MemInfoPath := TakeOption('--meminfo', Args);
      if HasOut and (OutDir = '') then
        Fail('після --out немає шляху до кешу');
      if HasOut and not IsSystemBuild then
        Usage;
      HasSource := Args.IndexOf('--source') >= 0;
      SourceDir := TakeOption('--source', Args);
      HasProject := Args.IndexOf('--project') >= 0;
      ProjectFile := TakeOption('--project', Args);
      if HasSource and (SourceDir = '') then
        Fail('після --source немає шляху до теки');
      if HasProject and (ProjectFile = '') then
        Fail('після --project немає файла проєкту');
      if HasSource <> HasProject then
        Fail('--source і --project потрібно вказати разом');
      HasVariants := Args.IndexOf('--variants') >= 0;
      VariantsDir := TakeOption('--variants', Args);
      if HasVariants and (VariantsDir = '') then
        Fail('після --variants немає шляху до теки');
      HasNarInfo := Args.IndexOf('--narinfo') >= 0;
      NarInfoPath := TakeOption('--narinfo', Args);
      if HasNarInfo and (NarInfoPath = '') then
        Fail('після --narinfo немає шляху до файла');
      HasTrustedKeys := Args.IndexOf('--trusted-keys') >= 0;
      TrustedKeysDir := TakeOption('--trusted-keys', Args);
      if HasTrustedKeys and (TrustedKeysDir = '') then
        Fail('після --trusted-keys немає шляху до теки');
      RequireSignature := Args.IndexOf('--require-signature') >= 0;
      if RequireSignature then
        Args.Delete(Args.IndexOf('--require-signature'));
      HasTrust := Args.IndexOf('--trust') >= 0;
      if HasTrust then
        Args.Delete(Args.IndexOf('--trust'));
      HasDryRun := Args.IndexOf('--dry-run') >= 0;
      if HasDryRun then
        Args.Delete(Args.IndexOf('--dry-run'));
      if HasTrust and (ParamStr(1) <> 'list') then
        Usage;
      if HasDryRun and (ParamStr(1) <> 'gc') then
        Usage;
      if HasHash and (ParamStr(1) <> 'install') then
        Usage;
      if (ParamStr(1) = 'gc') and not HasDryRun then
        Fail('bazar gc дозволено лише з --dry-run; видалення пакетів не підтримується');
      if (HasNarInfo or HasTrustedKeys or RequireSignature or HasVariants) and
         (ParamStr(1) <> 'install') then
        Usage;
      if HasCpuLevel and not ((ParamStr(1) = 'install') or (ParamStr(1) = 'build') or IsSystemBuild or
         ((ParamStr(1) = 'system') and (Args.IndexOf('image') >= 0))) then
        Usage;
      if HasFpc and not ((ParamStr(1) = 'build') or
         ((ParamStr(1) = 'install') and HasVariants) or IsSystemBuild) then
        Usage;
      if (HasSource or HasProject) and
         not ((ParamStr(1) = 'install') and HasVariants) then
        Usage;
      if HasVariants and HasNarInfo then
        Fail('для --variants покладіть відповідний файл .narinfo поруч із кожним .nar');
      if HasTrustedKeys and not (HasNarInfo or HasVariants) then
        Fail('--trusted-keys потребує --narinfo або --variants з файлами .narinfo');
      if RequireSignature and (not (HasNarInfo or HasVariants) or not HasTrustedKeys) then
        Fail('--require-signature потребує narinfo та --trusted-keys');
      HasArchive := Args.IndexOf('--archive') >= 0;
      Archive := TakeOption('--archive', Args);
      if HasArchive and (Archive = '') then
        Fail('після --archive немає шляху до NAR');
      if HasArchive and (ParamStr(1) <> 'check') then
        Usage;
      HasGeneration := Args.IndexOf('--generation') >= 0;
      GenerationText := TakeOption('--generation', Args);
      PreviousText := TakeOption('--previous', Args);
      SystemDirText := TakeOption('--system-dir', Args);
      HasConfig := Args.IndexOf('--config') >= 0;
      ConfigPath := TakeOption('--config', Args);
      if HasConfig and (ConfigPath = '') then
        Fail('після --config немає шляху до файла');
      if (HasGeneration or (PreviousText <> '') or (SystemDirText <> '') or
          HasConfig) and (ParamStr(1) <> 'system') then
        Usage;
      { Опції образу системи: лише для system image. }
      HasFirmware := Args.IndexOf('--firmware') >= 0;
      FirmwareText := TakeOption('--firmware', Args);
      if HasFirmware and (FirmwareText = '') then
        Fail('після --firmware немає значення');
      HasIdentity := Args.IndexOf('--identity') >= 0;
      IdentityText := TakeOption('--identity', Args);
      if HasIdentity and (IdentityText = '') then
        Fail('після --identity немає значення');
      HasDiskMib := Args.IndexOf('--disk-mib') >= 0;
      DiskMibText := TakeOption('--disk-mib', Args);
      if HasDiskMib and (DiskMibText = '') then
        Fail('після --disk-mib немає числа');
      HasConsent := Args.IndexOf('--consent') >= 0;
      ConsentText := TakeOption('--consent', Args);
      if HasConsent and (ConsentText = '') then
        Fail('після --consent немає дайджеста');
      HasLoader := Args.IndexOf('--loader') >= 0;
      ImageLoaderPath := TakeOption('--loader', Args);
      if HasLoader and (ImageLoaderPath = '') then
        Fail('після --loader немає шляху');
      HasKernel := Args.IndexOf('--kernel') >= 0;
      ImageKernelPath := TakeOption('--kernel', Args);
      if HasKernel and (ImageKernelPath = '') then
        Fail('після --kernel немає шляху');
      { --hw-confirmed був обіцянкою; тепер факти машини читаються з
        /proc/cpuinfo і /proc/meminfo (ADR 0050, п.3), тож ключ зайвий. }
      if Args.IndexOf('--hw-confirmed') >= 0 then
        Fail('--hw-confirmed більше не потрібен: факти машини читаються з ' +
          '/proc/cpuinfo і /proc/meminfo (або --cpuinfo/--meminfo)');
      HasHwConfirmed := False;
      HasPlanOnly := Args.IndexOf('--plan-only') >= 0;
      if HasPlanOnly then
        Args.Delete(Args.IndexOf('--plan-only'));
      if (HasFirmware or HasIdentity or HasDiskMib or HasConsent or HasLoader or
          HasKernel or HasHwConfirmed or HasPlanOnly) and
         not ((ParamStr(1) = 'system') and (Args.IndexOf('image') >= 0)) then
        Usage;
      if ParamStr(1) = 'test' then
        SelfTest
      else if (ParamStr(1) = 'narinfo-test') and (Args.Count = 0) then
        RunNarInfoSelfTest
      else if (ParamStr(1) = 'hash') and (Args.Count = 2) and
              (Args[0] = 'nix-base32') then
      begin
        Nix32Hash := NarInfoHashNixBase32(Args[1]);
        if Nix32Hash = '' then
          Fail('SHA-256 має бути рівно 64 hex-символи');
        WriteLn(Nix32Hash);
      end
      else if (ParamStr(1) = 'gc') and HasDryRun and (Args.Count = 0) then
      begin
        if (not BazarManagerGcPreview(Root, GcReport, GcError)) and
           (GcError <> '') then
          Fail(GcError);
        WriteLn(GcReport);
      end
      else if (ParamStr(1) = 'build') and (Args.Count = 2) then
      begin
        { Без --cpu-level ціль збірки задає package.card (BuildPackage). }
        Problem := '';
        if HasCpuLevel then
        begin
          if not BuildPackage(Args[0], Args[1], Root, CpuLevel, 0, FpcPath, '',
            BuiltLevel, Problem) then
            Fail(Problem);
        end
        else if not BuildPackage(Args[0], Args[1], Root, 0, 0, FpcPath, '',
          BuiltLevel, Problem) then
          Fail(Problem);
      end
      else if (ParamStr(1) = 'install') and (Args.Count = 1) then
      begin
        if not HasCpuLevel then
        begin
          CpuLevel := HostCpuLevel(HostConfirmed, HostNote);
          if HostConfirmed then
            WriteLn('спільний підтверджений CPU ISA: ', CardHardwareLevelName(CpuLevel))
          else
            WriteLn(HostNote);
        end;
        if HasVariants then
        begin
          Problem := '';
          if not InstallVariantOrBuild(VariantsDir, Args[0], SourceDir,
            ProjectFile, Root, Hash, TrustedKeysDir, RequireSignature, CpuLevel,
            FpcPath, Dest, SignerKeyName, SelectedLevel, BuiltLocally,
            Problem) then
            Fail(Problem);
        end
        else
        begin
          if InstallNarWithHardware(Args[0], Root, Hash, Dest, NarInfoPath,
            TrustedKeysDir, RequireSignature, SignerKeyName, CpuLevel, '', Problem) then
            WriteLn('встановлено: ', Dest)
          else if Problem <> '' then
            Fail(Problem)
          else
            WriteLn('уже встановлено: ', Dest);
        end;
        if SignerKeyName <> '' then
          WriteLn('підписав: ', SignerKeyName);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 3) and
              (Args[0] = 'image') then
      begin
        { Усі факти про ціль - явні: жодного припущення про прошивку, клас чи розмір. }
        if not HasIdentity then
          Fail('bazar system image потребує --identity: підтверджений факт про ціль');
        if not HasFirmware then
          Fail('bazar system image потребує --firmware uefi|bios');
        if not ((FirmwareText = 'uefi') or (FirmwareText = 'bios')) then
          Fail('--firmware має бути uefi або bios');
        if not HasCpuLevel then
          Fail('bazar system image потребує --cpu-level v1..v4');
        if not HasDiskMib then
          Fail('bazar system image потребує --disk-mib N');
        if not TryStrToInt(DiskMibText, DiskMib) or (DiskMib < 1) then
          Fail('--disk-mib має бути додатним цілим числом');
        if HasPlanOnly and (HasConsent or HasLoader or HasKernel) then
          Fail('--plan-only нічого не пише: --consent, --loader і --kernel тут не потрібні');

        ImageTarget.Path := Args[2];
        ImageTarget.Identity := IdentityText;
        ImageTarget.DiskMib := DiskMib;
        ImageTarget.Firmware := FirmwareText;
        ImageTarget.CpuLevel := CpuLevel;
        { Факти машини (ADR 0050, п.3): HwReportConfirmed більше не обіцянка з
          командного рядка, а наслідок звірки. Текст /proc/cpuinfo і
          /proc/meminfo (або --cpuinfo/--meminfo) читається тут. }
        if CpuInfoPath = '' then
          CpuInfoPath := '/proc/cpuinfo';
        if not FileExists(CpuInfoPath) then
          Fail('немає файла фактів про залізо: ' + CpuInfoPath);
        CpuInfoFile := TStringList.Create;
        CpuInfoFile.LoadFromFile(CpuInfoPath);
        ImageTarget.CpuInfoText := CpuInfoFile.Text;
        CpuInfoFile.Free;
        if MemInfoPath = '' then
          MemInfoPath := '/proc/meminfo';
        if FileExists(MemInfoPath) then
        begin
          MemInfoFile := TStringList.Create;
          MemInfoFile.LoadFromFile(MemInfoPath);
          ImageTarget.MemInfoText := MemInfoFile.Text;
          MemInfoFile.Free;
        end;
        ImageTarget.HwReportConfirmed := True;

        if not BazarSystemImagePlan(Args[1], ImageTarget, ImagePlan, SystemError) then
          Fail(SystemError);
        Write(ImagePlan.Text);
        WriteLn('план: ', ImagePlan.Digest);
        WriteLn('згода: ', BazarSystemImageConsent(ImagePlan, ImageTarget));

        if not HasPlanOnly then
        begin
          if not HasConsent then
            Fail('запис образу потребує --consent ДАЙДЖЕСТ (або --plan-only)');
          if not (HasLoader and HasKernel) then
            Fail('запис образу потребує --loader і --kernel');
          if not BazarSystemImageApply(Args[1], ImageTarget, ConsentText,
            ImageLoaderPath, ImageKernelPath, @ImageStep, SystemError) then
            Fail(SystemError);
          WriteLn('образ записано: ', ImageTarget.Path);
        end;
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'image') then
        Fail('bazar system image потребує ОБРАЗ: план містить target.path, тож шлях цілі ' +
          'входить у digest і потрібен уже на кроці плану')
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'manifest') then
      begin
        if not HasGeneration then
          Fail('bazar system manifest потребує --generation N');
        if not TryStrToQWord(GenerationText, Gen) then
          Fail('--generation має бути цілим числом');
        PrevGen := 0;
        if PreviousText <> '' then
          if not TryStrToQWord(PreviousText, PrevGen) then
            Fail('--previous має бути цілим числом');
        SystemIndexPath := Args[1];
        if not FileExists(SystemIndexPath) then
          Fail('немає індексу bazar-cache: ' + SystemIndexPath);
        IndexFile := TStringList.Create;
        IndexFile.LoadFromFile(SystemIndexPath);
        { Декларація налаштувань - лише типові значення в маніфесті; стан
          служби /var/lib/vyshnia/settings.conf вона не чіпає (ADR 0018). }
        SystemConfig.HasConfig := False;
        SetLength(SystemConfig.Entries, 0);
        SystemConfig.BlockText := '';
        SystemConfig.Digest := '';
        if HasConfig then
        begin
          if not FileExists(ConfigPath) then
          begin
            IndexFile.Free;
            Fail('немає декларації налаштувань: ' + ConfigPath);
          end;
          ManifestFile := TStringList.Create;
          ManifestFile.LoadFromFile(ConfigPath);
          ConfigDeclarationText := ManifestFile.Text;
          ManifestFile.Free;
          if not BazarSystemConfigParseDeclaration(ConfigDeclarationText,
            SystemConfig, SystemError) then
          begin
            IndexFile.Free;
            Fail(SystemError);
          end;
        end;
        if not BazarSystemManifestBuildConfig(IndexFile.Text, SystemConfig,
          BazarSystemHwNone, Gen,
          PrevGen, PreviousText <> '', SystemManifestText, SystemError) then
        begin
          IndexFile.Free;
          Fail(SystemError);
        end;
        IndexFile.Free;
        Write(SystemManifestText);
        if SystemDirText <> '' then
        begin
          if not BazarSystemGenerationSave(SystemDirText, SystemManifestText,
            Gen, SystemError) then
            Fail(SystemError);
          WriteLn(StdErr, 'покоління збережено: ', Gen, ' у ', SystemDirText);
        end;
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'switch') then
      begin
        if not HasGeneration then
          Fail('bazar system switch потребує --generation N');
        if not TryStrToQWord(GenerationText, Gen) then
          Fail('--generation має бути цілим числом');
        if not BazarSystemGenerationSwitch(Args[1], Gen, SystemError) then
          Fail(SystemError);
        WriteLn('активне покоління: ', Gen);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'rollback') then
      begin
        if not BazarSystemGenerationRollback(Args[1], Gen, SystemError) then
          Fail(SystemError);
        WriteLn('відкат до покоління: ', Gen);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'current') then
      begin
        if not BazarSystemGenerationCurrent(Args[1], Gen, SystemManifestText,
          SystemError) then
          Fail(SystemError);
        Write('generation=', Gen, #10);
        Write(SystemManifestText);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'config') then
      begin
        { Лише друк типових значень із маніфеста активного покоління: нічого
          не пишемо, /var/lib/vyshnia/settings.conf не чіпаємо (ADR 0018). }
        if not BazarSystemGenerationCurrent(Args[1], Gen, SystemManifestText,
          SystemError) then
          Fail(SystemError);
        if not BazarSystemConfigFromManifest(SystemManifestText, SystemConfig,
          SystemError) then
          Fail(SystemError);
        if not SystemConfig.HasConfig then
          Fail('покоління ' + IntToStr(Gen) + ' не містить налаштувань');
        if not BazarSystemConfigRender(SystemConfig, ConfigDefaultsText,
          SystemError) then
          Fail(SystemError);
        Write(ConfigDefaultsText);
        WriteLn(StdErr, 'типові налаштування покоління ', Gen, ', digest ',
          SystemConfig.Digest);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'interface') then
      begin
        { Оголошений інтерфейс із декларації (ADR 0050, п.4): ядро — це
          інтерфейс, тож Базар подає Кроні той набір, що оголошено. Нічого не
          пише і нічого не реєструє: лише друк того, що сказала декларація. }
        if DirectoryExists(Args[1]) then
        begin
          { Каталог поколінь: набір із маніфеста активного покоління. }
          if not BazarSystemGenerationCurrent(Args[1], Gen,
            SystemManifestText, SystemError) then
            Fail(SystemError);
          if not BazarSystemInterfaceFromManifest(SystemManifestText,
            InterfaceEntries, SystemError) then
            Fail(SystemError);
          WriteLn(StdErr, 'покоління ', Gen);
        end
        else
        begin
          { Файл декларації: набір просто з неї. }
          if not FileExists(Args[1]) then
            Fail('немає декларації системи: ' + Args[1]);
          DeclFile := TStringList.Create;
          DeclFile.LoadFromFile(Args[1]);
          if not BazarSystemDeclParse(DeclFile.Text, SysDecl, SystemError) then
          begin
            DeclFile.Free;
            Fail(SystemError);
          end;
          DeclFile.Free;
          if not BazarSystemInterfaceMake(SysDecl.InterfaceDesktop,
            SysDecl.InterfaceApps, SysDecl.InterfaceActions,
            SysDecl.InterfaceTheme, SysDecl.InterfaceLanguage,
            InterfaceEntries, SystemError) then
            Fail(SystemError);
        end;
        for InterfaceI := 0 to Length(InterfaceEntries) - 1 do
          WriteLn(InterfaceEntries[InterfaceI].Key, '=',
            InterfaceEntries[InterfaceI].Value);
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 3) and
              (Args[0] = 'verify') then
      begin
        if not FileExists(Args[1]) then
          Fail('немає маніфесту системи: ' + Args[1]);
        if not FileExists(Args[2]) then
          Fail('немає індексу bazar-cache: ' + Args[2]);
        ManifestFile := TStringList.Create;
        IndexFile := TStringList.Create;
        ManifestFile.LoadFromFile(Args[1]);
        IndexFile.LoadFromFile(Args[2]);
        if not BazarSystemManifestParse(ManifestFile.Text, IndexFile.Text,
          SysManifest, SystemError) then
        begin
          ManifestFile.Free;
          IndexFile.Free;
          Fail(SystemError);
        end;
        ManifestFile.Free;
        IndexFile.Free;
        WriteLn('manifest=1');
        WriteLn('generation=', SysManifest.Generation);
        if SysManifest.HasPrevious then
          WriteLn('previous=', SysManifest.PreviousGeneration)
        else
          WriteLn('previous=none');
        WriteLn('package.count=', Length(SysManifest.PackageIds));
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 2) and
              (Args[0] = 'verify-hw') then
      begin
        { Залізо в декларації (ADR 0050): заявлений рівень CPU не може бути
          вищим за підтверджений клас машини. }
        if not FileExists(Args[1]) then
          Fail('немає декларації системи: ' + Args[1]);
        DeclFile := TStringList.Create;
        DeclFile.LoadFromFile(Args[1]);
        if not BazarSystemDeclParse(DeclFile.Text, SysDecl, SystemError) then
        begin
          DeclFile.Free;
          Fail(SystemError);
        end;
        DeclFile.Free;
        if CpuInfoPath = '' then
          CpuInfoPath := '/proc/cpuinfo';
        if not FileExists(CpuInfoPath) then
          Fail('немає файла фактів про залізо: ' + CpuInfoPath);
        CpuInfoFile := TStringList.Create;
        CpuInfoFile.LoadFromFile(CpuInfoPath);
        CpuInfoText := CpuInfoFile.Text;
        CpuInfoFile.Free;
        if not BazarSystemHwCheck(SysDecl.CpuLevel, CpuInfoText,
          ConfirmedLevel, SystemError) then
          Fail(SystemError);
        WriteLn('ціль збірки: x86-64-v', SysDecl.CpuLevel,
          '; підтверджений клас машини: x86-64-v', ConfirmedLevel);
        if SysDecl.HwMemoryMib > 0 then
        begin
          if MemInfoPath = '' then
            MemInfoPath := '/proc/meminfo';
          if not FileExists(MemInfoPath) then
            Fail('немає файла фактів про пам''ять: ' + MemInfoPath);
          MemInfoFile := TStringList.Create;
          MemInfoFile.LoadFromFile(MemInfoPath);
          MemInfoText := MemInfoFile.Text;
          MemInfoFile.Free;
          if not BazarSystemMemCheck(SysDecl.HwMemoryMib, MemInfoText,
            TotalMib, SystemError) then
            Fail(SystemError);
          WriteLn('пам''ять: оголошено ', SysDecl.HwMemoryMib,
            ' МіБ, машина має ', TotalMib, ' МіБ');
        end;
      end
      else if (ParamStr(1) = 'system') and (Args.Count = 4) and
              (Args[0] = 'profile') then
      begin
        { Активація покоління: профіль із симлінками на пакети активного
          покоління (bazar_system_profile). }
        if not BazarSystemProfileActivate(Args[1], Args[2], Args[3], Gen,
          SystemError) then
          Fail(SystemError);
        WriteLn('профіль: ', Args[3], ' -> ', Args[3], '-', Gen);
      end
      else if IsSystemBuild and (Args.Count = 2) and (Args[0] = 'build') then
      begin
        { Покоління типово перше: build і system manifest мусять дати однаковий
          system.manifest для тієї самої декларації. }
        Gen := 1;
        if HasGeneration and not TryStrToQWord(GenerationText, Gen) then
          Fail('--generation має бути цілим числом');
        PrevGen := 0;
        if PreviousText <> '' then
          if not TryStrToQWord(PreviousText, PrevGen) then
            Fail('--previous має бути цілим числом');
        if not HasOut then
          Fail('bazar system build потребує --out КЕШ');
        if HasCpuLevel then
          SystemCpuLevel := CpuLevel
        else
          SystemCpuLevel := 0;
        { --kistochka не задано, а --fpc вказує на Кісточку - беремо його. }
        if (KistochkaPath = '') and (FpcPath <> '') and
           IsKistochkaCompiler(FpcPath) then
          KistochkaPath := FpcPath;
        SystemError := '';
        if not BazarSystemBuild(Args[1], Root, OutDir, FpcPath, KistochkaPath,
          SystemCpuLevel, Gen, PrevGen, PreviousText <> '', SystemError) then
          Fail(SystemError);
        WriteLn('кеш: ', IncludeTrailingPathDelimiter(OutDir));
        WriteLn('покоління: ', Gen);
      end
      else if (ParamStr(1) = 'trust') and (Args.Count = 1) then
      begin
        Problem := '';
        if not BazarManagerTrust(Args[0], Root, SignerKeyName,
          SignerKeyFingerprint, Problem) then
        begin
          if Problem <> '' then
            Fail('trust receipt недійсний: ' + Problem);
          Fail('пакет не має збереженого результату перевірки підпису');
        end;
        WriteLn('підписав: ', SignerKeyName);
        WriteLn('відбиток ключа SHA-256: ', SignerKeyFingerprint);
      end
      else if (ParamStr(1) = 'check') and (Args.Count = 1) then
      begin
        if IsLink(Args[0]) or not DirectoryExists(Args[0]) then
          Fail('каталог пакета не знайдено або це символьне посилання: ' + Args[0]);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Args[0])));
        if HasArchive then
        begin
          if not RequirePackageMatchesArchive(Args[0], Archive, Problem) then
            Fail(Problem);
          WriteLn('повний SHA-256 збігається з архівом');
        end
        else if not RequirePackageContentId(Args[0], PackageId, Problem) then
          Fail(Problem);
        if CheckCard(Args[0], Dest, Problem) then
          WriteLn('картка дійсна: ', Dest)
        else if Problem <> '' then
          Fail(Problem)
        else
          WriteLn('картки нема (пакет без значка й вікон)');
        if not DependencyStatus(Args[0], PackageId, Root, Missing, Cycle, Problem) then
        begin
          if Problem <> '' then
            Fail('не вдалося перевірити залежності: ' + Problem);
          if Cycle <> '' then
            Fail('циклічні залежності: ' + Cycle);
          Fail('бракує залежностей: ' + Missing);
        end;
        WriteLn('залежності задоволено');
      end
      else if (ParamStr(1) = 'list') and (Args.Count = 0) then
      begin
        if not ListBazar(Root, HasTrust, Problem) then
          Fail(Problem);
      end
      else if (ParamStr(1) = 'remove') and (Args.Count = 1) then
      begin
        if not RemoveInstalled(Args[0], Root, Problem) then
          Fail(Problem);
        WriteLn('видалено: ', Args[0]);
      end
      else if (ParamStr(1) = 'pack') and (Args.Count = 2) then
      begin
        if not PackNarSafely(Args[0], Args[1], Problem) then
          Fail(Problem);
      end
      else if (ParamStr(1) = 'unpack') and (Args.Count = 2) then
      begin
        if not RequireRegularInputFile(Args[0], 'архів для unpack', Problem) then
          Fail(Problem);
        F := TFileStream.Create(Args[0], fmOpenRead or fmShareDenyWrite);
        if not UnpackNarSafely(F, Args[1], Problem) then
        begin
          F.Free;
          Fail(Problem);
        end;
        F.Free;
      end
      else if (ParamStr(1) = 'hardware') and (Args.Count = 1) and
              (Args[0] = 'probe') then
      begin
        { Факти машини (ADR 0050, крок 1; #3531): рівень ISA з /proc/cpuinfo, прошивка
          з /sys/firmware, PCI зі звіту ядра або /sys, докази з /etc/wsm. Чого машина
          не сказала, того в профілі немає: ані вгаданих, ані усталених рядків. }
        HardwareSources.CpuInfoPath := '';
        HardwareSources.KernelReportPath := '';
        HardwareSources.SysRoot := '';
        if HasHwReport then
          HardwareSources.KernelReportPath := HwReportPath;
        if not HardwareProfileProbe(HardwareSources, HwProfile, SystemError) then
          Fail(SystemError);
        if not HardwareProfileSerialize(HwProfile, SystemManifestText,
          SystemError) then
          Fail(SystemError);
        Write(SystemManifestText);
        HardwarePath := IncludeTrailingPathDelimiter(Root) +
          HardwareManifestName;
        if not HardwareProfileWrite(HardwarePath, HwProfile, SystemError) then
          Fail(SystemError);
        WriteLn(StdErr, 'профіль заліза записано: ', HardwarePath);
      end
      else
        Usage;
  Args.Free;
end.
