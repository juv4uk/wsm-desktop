{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест декларативних налаштувань системи Bazar (ADR 0049, крок 5). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_system_config_selftest;

uses
  SysUtils, Classes, bazar_system_config, bazar_system_manifest, bazar_system_generation,
  cwstring, wsm_utf8_locale;

const
  FixtureIndex =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-a1b3fb3 1sc03mxdyinwimnj60zfpqlj6qgb7my4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10;

  { Декларація в довільному порядку: канонічний блок мусить бути той самий. }
  Declaration =
    '# типові налаштування системи' + #10 +
    'screen.keyboard=us' + #10 +
    'user.1=olena' + #10 +
    'service.2=network' + #10 +
    'language=uk' + #10 +
    'service.1=sshd' + #10;

  CanonicalBlock =
    'config.count=5' + #10 +
    'config.1=language=uk' + #10 +
    'config.2=service.1=sshd' + #10 +
    'config.3=service.2=network' + #10 +
    'config.4=user.1=olena' + #10 +
    'config.5=screen.keyboard=us' + #10;

  { Значення стабільне: пораховано окремо (sha256 канонічного блоку). }
  CanonicalDigest = 'sha256:' +
    '32678fd9f2ac40f64f80e3f37c0b39eaf52b6881b75d5303f2278db9989a4cf9';

  { Маніфест без налаштувань мусить бути байт-у-байт таким, як до кроку 5. }
  ManifestWithoutConfig =
    'manifest=1' + #10 +
    'source=bazar-cache' + #10 +
    'generation=2' + #10 +
    'previous=1' + #10 +
    'package.count=4' + #10 +
    'package.1=bazar-0.1.0-1f7f00f' + #10 +
    'package.2=vyshnia-0.1.0-a1b3fb3' + #10 +
    'package.3=hodynnyk-1.0-b9b6ff8' + #10 +
    'package.4=fpc-3.3.1-a1739be' + #10;

  SettingsPath = '/var/lib/vyshnia/settings.conf';

var
  Checks, Failures: LongInt;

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
  { У FPC mode немає try..finally: потік звільняється на кожному шляху. }
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if Stream.Size > 1024 * 1024 then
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

function WriteTextFile(const Path, Text: string): Boolean;
var
  Stream: TFileStream;
begin
  WriteTextFile := False;
  Stream := TFileStream.Create(Path, fmCreate);
  if Length(Text) > 0 then
    Stream.WriteBuffer(Text[1], Length(Text));
  Stream.Free;
  WriteTextFile := True;
end;

function DeclarationRejects(const Text: string): Boolean;
var
  Bad: TSystemConfig;
  Problem: string;
begin
  DeclarationRejects := not BazarSystemConfigParseDeclaration(Text, Bad,
    Problem);
end;

function ManifestRejects(const ManifestText: string): Boolean;
var
  Parsed: TSystemManifest;
  Problem: string;
begin
  ManifestRejects := not BazarSystemManifestParse(ManifestText, FixtureIndex,
    Parsed, Problem);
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

var
  Config, ParsedConfig: TSystemConfig;
  Entries: TSystemConfigEntries;
  Manifest: TSystemManifest;
  ManifestText, WithConfigText, RebuiltText, BadText, ErrorText: string;
  RenderText, DeclarationText, Manifest1: string;
  PackageIds: TSystemPackageIds;
  Dir, GenDir, SettingsSentinel, SettingsBefore: string;
  Gen: QWord;
  SettingsExisted, Ok: Boolean;
  I: LongInt;

begin
  Checks := 0;
  Failures := 0;
  ErrorText := '';

  { Декларація розбирається, блок і digest канонічні й стабільні. }
  Check('декларація розбирається',
    BazarSystemConfigParseDeclaration(Declaration, Config, ErrorText));
  Check('канонічний блок детермінований і впорядкований',
    Config.HasConfig and (Config.BlockText = CanonicalBlock));
  Check('digest блоку дорівнює sha256 його канонічного тексту',
    Config.Digest = CanonicalDigest);
  Check('digest блоку перераховується тим самим входом',
    BazarSystemConfigBlockDigest(CanonicalBlock) = CanonicalDigest);
  Check('повторний розбір дає байт-ідентичний блок',
    BazarSystemConfigParseDeclaration(Declaration, ParsedConfig, ErrorText) and
    (ParsedConfig.BlockText = Config.BlockText) and
    (ParsedConfig.Digest = Config.Digest));
  Check('блок розбирається назад у ті самі записи',
    BazarSystemConfigBlockParse(Config.BlockText, Entries, ErrorText) and
    (Length(Entries) = Length(Config.Entries)));
  Ok := Length(Entries) = Length(Config.Entries);
  if Ok then
    for I := 0 to Length(Entries) - 1 do
      if (Entries[I].Key <> Config.Entries[I].Key) or
         (Entries[I].Value <> Config.Entries[I].Value) then
        Ok := False;
  Check('ключі й значення записів збігаються після кола', Ok);
  Check('друк декларації дає вихідні значення',
    BazarSystemConfigRender(Config, RenderText, ErrorText) and
    (Pos('language=uk' + #10, RenderText) > 0) and
    (Pos('service.2=network' + #10, RenderText) > 0) and
    (Pos('screen.keyboard=us' + #10, RenderText) > 0));
  DeclarationText := 'language=uk' + #10 + 'screen.keyboard=us' + #10;
  Check('інша декларація дає інший digest',
    BazarSystemConfigParseDeclaration(DeclarationText, ParsedConfig,
      ErrorText) and (ParsedConfig.Digest <> Config.Digest));

  { Хиба в декларації - відмова з причиною. }
  Check('декларація без language відхиляється',
    DeclarationRejects('service.1=sshd' + #10));
  Check('невідомий ключ декларації відхиляється',
    DeclarationRejects('language=uk' + #10 + 'shell=/bin/sh' + #10));
  Check('повторний ключ декларації відхиляється',
    DeclarationRejects('language=uk' + #10 + 'language=uk' + #10));
  Check('повторний номер service.N відхиляється',
    DeclarationRejects('language=uk' + #10 + 'service.1=sshd' + #10 +
      'service.1=ntp' + #10));
  Check('діра в номерах service.N відхиляється',
    DeclarationRejects('language=uk' + #10 + 'service.1=sshd' + #10 +
      'service.3=ntp' + #10));
  Check('нульовий і з нулем попереду номер відхиляється',
    DeclarationRejects('language=uk' + #10 + 'service.0=sshd' + #10) and
    DeclarationRejects('language=uk' + #10 + 'service.01=sshd' + #10));
  Check('керівний символ у декларації відхиляється',
    DeclarationRejects('language=uk' + #10 + 'screen.tty=vt' + #7 + '1' + #10));
  Check('значення з = у декларації відхиляється',
    DeclarationRejects('language=uk' + #10 + 'screen.kbd=us=1' + #10));
  Check('хибна мова відхиляється',
    DeclarationRejects('language=english' + #10) and
    DeclarationRejects('language=UK' + #10));
  Check('порожня декларація відхиляється', DeclarationRejects(''));
  Check('завелика декларація відхиляється',
    DeclarationRejects('language=uk' + #10 +
      'screen.big=' + StringOfChar('a', ConfigDeclarationMaxBytes) + #10));
  Check('повторне ім''я служби відхиляється',
    DeclarationRejects('language=uk' + #10 + 'service.1=sshd' + #10 +
      'service.2=sshd' + #10));
  Check('рядок без = у декларації відхиляється',
    DeclarationRejects('language=uk' + #10 + 'service.1' + #10));

  { Маніфест: без налаштувань він байт-у-байт старий. }
  Check('маніфест без налаштувань збирається',
    BazarSystemManifestBuild(FixtureIndex, 2, 1, True, ManifestText,
      ErrorText));
  Check('маніфест без налаштувань байт-у-байт як до кроку 5',
    ManifestText = ManifestWithoutConfig);
  Check('у маніфесті без налаштувань немає жодного ключа config',
    (Pos('config', ManifestText) = 0));
  Check('маніфест без налаштувань розбирається',
    BazarSystemManifestParse(ManifestText, FixtureIndex, Manifest,
      ErrorText));
  Check('розібраний маніфест без налаштувань дає HasConfig=False',
    (not Manifest.HasConfig) and (Length(Manifest.ConfigEntries) = 0) and
    (Manifest.ConfigDigest = ''));
  Check('маніфест без налаштувань серіалізується назад тими самими байтами',
    BazarCacheIndexParse(FixtureIndex, PackageIds, ErrorText) and
    BazarSystemManifestParse(ManifestText, FixtureIndex, Manifest,
      ErrorText) and
    BazarSystemManifestSerialize(Manifest, PackageIds, RebuiltText,
      ErrorText) and (RebuiltText = ManifestText));
  Check('налаштування в маніфест: збірка',
    BazarSystemManifestBuildConfig(FixtureIndex, Config, BazarSystemHwNone,
      2, 1, True, WithConfigText, ErrorText));
  Check('блок config і config-digest дописані після package.N',
    (Pos('package.4=fpc-3.3.1-a1739be' + #10 + 'config.count=5' + #10,
      WithConfigText) > 0) and
    (Pos('config-digest=' + CanonicalDigest + #10, WithConfigText) > 0));
  Check('манiфест із налаштуваннями розбирається',
    BazarSystemManifestParse(WithConfigText, FixtureIndex, Manifest,
      ErrorText));
  Check('розібраний маніфест несе ті самі записи й digest',
    Manifest.HasConfig and (Manifest.ConfigDigest = CanonicalDigest) and
    (Length(Manifest.ConfigEntries) = Length(Config.Entries)) and
    (Manifest.ConfigEntries[0].Key = 'language') and
    (Manifest.ConfigEntries[0].Value = 'uk'));
  Check('манiфест із налаштуваннями серіалізується назад тими самими байтами',
    BazarSystemManifestParse(WithConfigText, FixtureIndex, Manifest,
      ErrorText) and
    BazarSystemManifestSerialize(Manifest, PackageIds, RebuiltText,
      ErrorText) and (RebuiltText = WithConfigText));

  { Хиби в блоці config - відмова. }
  BadText := ReplaceOnce(WithConfigText, 'config.1=language=uk',
    'config.1=language=en');
  Check('підмінене значення без нового digest відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config-digest=' + CanonicalDigest,
    'config-digest=sha256:' + StringOfChar('0', 64));
  Check('чужий config-digest відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config-digest=' + CanonicalDigest +
    #10, '');
  Check('config.count без config-digest відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := WithConfigText + 'config-digest=' + CanonicalDigest + #10;
  Check('повторний config-digest відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config.count=5' + #10,
    'config.count=4' + #10);
  Check('config.count, менший за кількість записів, відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config.5=screen.keyboard=us' + #10,
    '');
  Check('діра в config.N відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config.count=5' + #10,
    'config.count=5' + #10 + 'config.extra=1' + #10);
  Check('невідомий ключ config.extra відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText,
    'config.1=language=uk' + #10 + 'config.2=service.1=sshd' + #10,
    'config.1=service.1=sshd' + #10 + 'config.2=language=uk' + #10);
  Check('неканонічний порядок у config.N відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));
  BadText := ReplaceOnce(WithConfigText, 'config.2=service.1=sshd',
    'config.2=service.7=sshd');
  Check('ключ service.7 поза межами config.count відхиляється',
    (BadText <> WithConfigText) and ManifestRejects(BadText));

  { Серіалізація відмовляє, коли digest не відповідає блоку. }
  if BazarSystemManifestParse(WithConfigText, FixtureIndex, Manifest,
    ErrorText) then
  begin
    Manifest.ConfigDigest := 'sha256:' + StringOfChar('0', 64);
    Check('серіалізація з чужим digest відхиляється',
      not BazarSystemManifestSerialize(Manifest, PackageIds, RebuiltText,
        ErrorText));
  end
  else
    Check('серіалізація з чужим digest відхиляється', False);

  { Типові налаштування активного покоління читаються з маніфеста. }
  Dir := GetTempDir + 'bazar-system-config-selftest-' +
    IntToStr(Int64(GetProcessID));
  GenDir := Dir + '/generations';
  ForceDirectories(GenDir);
  DeleteFile(Dir + '/current');
  DeleteFile(GenDir + '/1');
  DeleteFile(GenDir + '/2');
  Ok := BazarSystemGenerationSave(Dir, WithConfigText, 2, ErrorText);
  Check('покоління з налаштуваннями зберігається', Ok);
  Ok := BazarSystemGenerationSwitch(Dir, 2, ErrorText);
  Check('покоління 2 стає активним', Ok);
  Ok := BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText);
  Check('активне покоління читається', Ok and (Gen = 2));
  Ok := BazarSystemConfigFromManifest(ManifestText, ParsedConfig, ErrorText);
  Check('типові налаштування активного покоління читаються',
    Ok and ParsedConfig.HasConfig and
    (ParsedConfig.Digest = CanonicalDigest) and
    BazarSystemConfigRender(ParsedConfig, RenderText, ErrorText) and
    (RenderText = 'language=uk' + #10 + 'service.1=sshd' + #10 +
      'service.2=network' + #10 + 'user.1=olena' + #10 +
      'screen.keyboard=us' + #10));
  Check('маніфест без налаштувань дає HasConfig=False і в читанні',
    BazarSystemConfigFromManifest(ManifestWithoutConfig, ParsedConfig,
      ErrorText) and (not ParsedConfig.HasConfig));
  Check('маніфест із підміненим digest у читанні відхиляється',
    not BazarSystemConfigFromManifest(ReplaceOnce(WithConfigText,
      'config-digest=' + CanonicalDigest, 'config-digest=sha256:' +
      StringOfChar('f', 64)), ParsedConfig, ErrorText));

  { Відкат не чіпає стан служби /var/lib/vyshnia/settings.conf (ADR 0018). }
  SettingsExisted := FileExists(SettingsPath);
  SettingsBefore := '';
  if SettingsExisted then
    ReadTextFile(SettingsPath, SettingsBefore);
  SettingsSentinel := Dir + '/settings.conf';
  WriteTextFile(SettingsSentinel, 'language=uk' + #10 + 'tty=vt2' + #10);
  Manifest1 := ReplaceOnce(ReplaceOnce(ManifestWithoutConfig,
    'generation=2' + #10, 'generation=1' + #10), 'previous=1' + #10,
    'previous=none' + #10);
  Ok := BazarSystemGenerationSave(Dir, Manifest1, 1, ErrorText);
  Check('покоління 1 (без налаштувань) зберігається', Ok);
  Check('покоління 2 має previous=1', Pos('previous=1' + #10,
    WithConfigText) > 0);
  Check('відкат веде на покоління 1',
    BazarSystemGenerationRollback(Dir, Gen, ErrorText) and (Gen = 1));
  Check('після відкату current = 1',
    BazarSystemGenerationCurrent(Dir, Gen, ManifestText, ErrorText) and
    (Gen = 1) and (ManifestText = Manifest1));
  Check('відкат не створив і не змінив /var/lib/vyshnia/settings.conf',
    FileExists(SettingsPath) = SettingsExisted);
  if SettingsExisted then
  begin
    ReadTextFile(SettingsPath, RenderText);
    Check('вміст /var/lib/vyshnia/settings.conf не змінився',
      RenderText = SettingsBefore);
  end
  else
    Check('вміст /var/lib/vyshnia/settings.conf не змінився', True);
  Check('сторонній settings.conf у каталозі поколінь не чіпається',
    ReadTextFile(SettingsSentinel, RenderText) and
    (RenderText = 'language=uk' + #10 + 'tty=vt2' + #10));
  Check('маніфест покоління 2 з налаштуваннями лишився незмінним після відкату',
    BazarSystemGenerationRead(Dir, 2, ManifestText, ErrorText) and
    (ManifestText = WithConfigText));

  DeleteFile(SettingsSentinel);
  DeleteFile(Dir + '/current');
  DeleteFile(Dir + '/current.tmp');
  DeleteFile(GenDir + '/1');
  DeleteFile(GenDir + '/2');
  RemoveDir(GenDir);
  RemoveDir(Dir);

  WriteLn;
  WriteLn('Bazar system config: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
end.
