{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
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
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program bazar;

{ Тут лише команди. Встановлення й сховище - bazar_manager, збірка з джерел -
  bazar_build, самоперевірка - bazar_selftest. }

uses
  SysUtils, Classes, bazar_nar, bazar_dependencies, bazar_narinfo, bazar_manager,
  bazar_build, bazar_selftest, vy_card, cwstring, wsm_utf8_locale;

procedure Usage;
begin
  WriteLn(StdErr, 'bazar install ПАКЕТ.nar [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]');
  WriteLn(StdErr, 'bazar install --variants ТЕКА ІМ''Я-ВЕРСІЯ [--cpu-level v1..v4] [--source ДЖЕРЕЛА --project ПРОЄКТ.pas] [--fpc КОМПІЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'bazar build ТЕКА_ДЖЕРЕЛ ПРОЄКТ.pas [--cpu-level v1..v4] [--fpc КОМПІЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'без --cpu-level береться спільний підтверджений ISA хоста, інакше v1; build: ціль визначає package.card');
  WriteLn(StdErr, 'bazar list [--trust] [--root ПАПКА] | bazar remove ІМ''Я-ВЕРСІЯ-7HEX [--root ПАПКА]');
  WriteLn(StdErr, 'bazar check ПАПКА [--archive ПАКЕТ.nar] | bazar pack ПАПКА ФАЙЛ.nar');
  WriteLn(StdErr, 'bazar unpack ФАЙЛ.nar ПАПКА | bazar gc --dry-run [--root ПАПКА]');
  WriteLn(StdErr, 'bazar test | bazar narinfo-test');
  WriteLn(StdErr, 'bazar hash nix-base32 SHA256HEX');
  Halt(2);
end;

{ Дістає значення ключа --name з параметрів і забирає його; повертає значення або порожній рядок. }
function TakeOption(const Key: string; var Args: TStringList): string;
var
  I: Integer;
begin
  Result := '';
  I := Args.IndexOf(Key);
  if I < 0 then
    Exit;
  if I + 1 >= Args.Count then
    raise ENar.Create('після ' + Key + ' немає значення');
  Result := Args[I + 1];
  Args.Delete(I + 1);
  Args.Delete(I);
end;

var
  F: TFileStream;
  Args: TStringList;
  I: Integer;
  Root, Hash, Nix32Hash, Archive, Dest, Missing, Cycle, Problem, PackageId: string;
  GcReport, GcError: string;
  NarInfoPath, TrustedKeysDir, SignerKeyName, SignerKeyFingerprint: string;
  CpuLevelText, VariantsDir, SelectedFile, SelectedHash, SelectedNarInfo, Reason: string;
  CpuLevel, SelectedLevel: Byte;
  HasArchive, HasNarInfo, HasTrustedKeys, RequireSignature: Boolean;
  HasCpuLevel, HasVariants, HasTrust, HasDryRun, HasHash, HasRoot: Boolean;
  FpcPath, SourceDir, ProjectFile, HostNote: string;
  HasFpc, HasSource, HasProject, BuiltLocally, HostConfirmed: Boolean;
  BuiltLevel: Byte;
begin
  if ParamCount < 1 then
    Usage;
  Args := TStringList.Create;
  try
    for I := 2 to ParamCount do
      Args.Add(ParamStr(I));
    try
      Root := GetEnvironmentVariable('BAZAR_ROOT');
      if Root = '' then
        Root := '/bazar';
      HasRoot := Args.IndexOf('--root') >= 0;
      Root := TakeOption('--root', Args);
      if HasRoot and (Root = '') then
        raise ENar.Create('після --root немає шляху');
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
        raise ENar.Create('--cpu-level має бути v1, v2, v3 або v4');
      HasFpc := Args.IndexOf('--fpc') >= 0;
      FpcPath := TakeOption('--fpc', Args);
      if HasFpc and (FpcPath = '') then
        raise ENar.Create('після --fpc немає шляху до компілятора');
      HasSource := Args.IndexOf('--source') >= 0;
      SourceDir := TakeOption('--source', Args);
      HasProject := Args.IndexOf('--project') >= 0;
      ProjectFile := TakeOption('--project', Args);
      if HasSource and (SourceDir = '') then
        raise ENar.Create('після --source немає шляху до теки');
      if HasProject and (ProjectFile = '') then
        raise ENar.Create('після --project немає файла проєкту');
      if HasSource <> HasProject then
        raise ENar.Create('--source і --project потрібно вказати разом');
      HasVariants := Args.IndexOf('--variants') >= 0;
      VariantsDir := TakeOption('--variants', Args);
      if HasVariants and (VariantsDir = '') then
        raise ENar.Create('після --variants немає шляху до теки');
      HasNarInfo := Args.IndexOf('--narinfo') >= 0;
      NarInfoPath := TakeOption('--narinfo', Args);
      if HasNarInfo and (NarInfoPath = '') then
        raise ENar.Create('після --narinfo немає шляху до файла');
      HasTrustedKeys := Args.IndexOf('--trusted-keys') >= 0;
      TrustedKeysDir := TakeOption('--trusted-keys', Args);
      if HasTrustedKeys and (TrustedKeysDir = '') then
        raise ENar.Create('після --trusted-keys немає шляху до теки');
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
        raise ENar.Create('bazar gc дозволено лише з --dry-run; видалення пакетів не підтримується');
      if (HasNarInfo or HasTrustedKeys or RequireSignature or HasVariants) and
         (ParamStr(1) <> 'install') then
        Usage;
      if HasCpuLevel and not ((ParamStr(1) = 'install') or (ParamStr(1) = 'build')) then
        Usage;
      if HasFpc and not ((ParamStr(1) = 'build') or
         ((ParamStr(1) = 'install') and HasVariants)) then
        Usage;
      if (HasSource or HasProject) and
         not ((ParamStr(1) = 'install') and HasVariants) then
        Usage;
      if HasVariants and HasNarInfo then
        raise ENar.Create('для --variants покладіть відповідний файл .narinfo поруч із кожним .nar');
      if HasTrustedKeys and not (HasNarInfo or HasVariants) then
        raise ENar.Create('--trusted-keys потребує --narinfo або --variants з файлами .narinfo');
      if RequireSignature and (not (HasNarInfo or HasVariants) or not HasTrustedKeys) then
        raise ENar.Create('--require-signature потребує narinfo та --trusted-keys');
      HasArchive := Args.IndexOf('--archive') >= 0;
      Archive := TakeOption('--archive', Args);
      if HasArchive and (Archive = '') then
        raise ENar.Create('після --archive немає шляху до NAR');
      if HasArchive and (ParamStr(1) <> 'check') then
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
          raise ENar.Create('SHA-256 має бути рівно 64 hex-символи');
        WriteLn(Nix32Hash);
      end
      else if (ParamStr(1) = 'gc') and HasDryRun and (Args.Count = 0) then
      begin
        if (not BazarManagerGcPreview(Root, GcReport, GcError)) and
           (GcError <> '') then
          raise ENar.Create(GcError);
        WriteLn(GcReport);
      end
      else if (ParamStr(1) = 'build') and (Args.Count = 2) then
      begin
        { Без --cpu-level ціль збірки задає package.card (BuildPackage). }
        if HasCpuLevel then
          BuildPackage(Args[0], Args[1], Root, CpuLevel, 0, FpcPath, '', BuiltLevel)
        else
          BuildPackage(Args[0], Args[1], Root, 0, 0, FpcPath, '', BuiltLevel);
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
          InstallVariantOrBuild(VariantsDir, Args[0], SourceDir, ProjectFile,
            Root, Hash, TrustedKeysDir, RequireSignature, CpuLevel, FpcPath,
            Dest, SignerKeyName, SelectedLevel, BuiltLocally);
        end
        else if InstallNarWithHardware(Args[0], Root, Hash, Dest, NarInfoPath,
          TrustedKeysDir, RequireSignature, SignerKeyName, CpuLevel, '') then
          WriteLn('встановлено: ', Dest)
        else
          WriteLn('уже встановлено: ', Dest);
        if SignerKeyName <> '' then
          WriteLn('підписав: ', SignerKeyName);
      end
      else if (ParamStr(1) = 'trust') and (Args.Count = 1) then
      begin
        Problem := '';
        if not BazarManagerTrust(Args[0], Root, SignerKeyName,
          SignerKeyFingerprint, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('trust receipt недійсний: ' + Problem);
          raise ENar.Create('пакет не має збереженого результату перевірки підпису');
        end;
        WriteLn('підписав: ', SignerKeyName);
        WriteLn('відбиток ключа SHA-256: ', SignerKeyFingerprint);
      end
      else if (ParamStr(1) = 'check') and (Args.Count = 1) then
      begin
        if IsLink(Args[0]) or not DirectoryExists(Args[0]) then
          raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Args[0]);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Args[0])));
        if HasArchive then
        begin
          RequirePackageMatchesArchive(Args[0], Archive);
          WriteLn('повний SHA-256 збігається з архівом');
        end
        else
          RequirePackageContentId(Args[0], PackageId);
        if CheckCard(Args[0], Dest) then
          WriteLn('картка дійсна: ', Dest)
        else
          WriteLn('картки нема (пакет без значка й вікон)');
        if not DependencyStatus(Args[0], PackageId, Root, Missing, Cycle, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('не вдалося перевірити залежності: ' + Problem);
          if Cycle <> '' then
            raise ENar.Create('циклічні залежності: ' + Cycle);
          raise ENar.Create('бракує залежностей: ' + Missing);
        end;
        WriteLn('залежності задоволено');
      end
      else if (ParamStr(1) = 'list') and (Args.Count = 0) then
        ListBazar(Root, HasTrust)
      else if (ParamStr(1) = 'remove') and (Args.Count = 1) then
      begin
        RemoveInstalled(Args[0], Root);
        WriteLn('видалено: ', Args[0]);
      end
      else if (ParamStr(1) = 'pack') and (Args.Count = 2) then
        PackNarSafely(Args[0], Args[1])
      else if (ParamStr(1) = 'unpack') and (Args.Count = 2) then
      begin
        RequireRegularInputFile(Args[0], 'архів для unpack');
        F := TFileStream.Create(Args[0], fmOpenRead or fmShareDenyWrite);
        try
          UnpackNarSafely(F, Args[1]);
        finally
          F.Free;
        end;
      end
      else
        Usage;
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'bazar: ', E.Message);
        Halt(1);
      end;
    end;
  finally
    Args.Free;
  end;
end.
