{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест блоку інтерфейсу покоління (ADR 0050, п.4).

  Перевіряє: набір із декларації (desktop, app.N, action.N, theme, language)
  у канонічному порядку; канонічний блок interface.count=N +
  interface.N=ключ=значення і його digest; розбір блоку й маніфесту з
  інтерфейсом; звірку interface-digest; відмови на неканонічний порядок,
  повтор, дірку в номерах, недопустимий символ і підмінений digest.
}
program bazar_system_interface_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_system_interface, bazar_system_manifest, bazar_system_config;

var
  Total, Failed: LongInt;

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

const
  FixtureIndex = 'smoke-1.0-c81b4c1 0wwyl3q2y1dkxq4p14h1p4gj2zzhmfk0.narinfo'#10;

var
  Entries, Parsed: TSystemInterfaceEntries;
  Apps, Actions: TSystemInterfaceNames;
  Block, Rebuilt, Err, ManifestText, Digest, BadBlock: string;
  Manifest: TSystemManifest;
  EmptyConfig: TSystemConfig;

begin
  Total := 0;
  Failed := 0;

  SetLength(Apps, 2);
  Apps[0] := 'hodynnyk';
  Apps[1] := 'fm';
  SetLength(Actions, 2);
  Actions[0] := 'vy_settings:clock';
  Actions[1] := 'vy_fm:open';

  Check('набір із декларації складається',
    BazarSystemInterfaceMake('vyshnia', Apps, Actions, 'vyshneva', 'uk',
      Entries, Err));
  Check('сім записів у канонічному порядку',
    (Length(Entries) = 7) and (Entries[0].Key = 'desktop') and
    (Entries[1].Key = 'app.1') and (Entries[3].Key = 'action.1') and
    (Entries[5].Key = 'theme') and (Entries[6].Key = 'language'));

  Check('порожня декларація дає порожній набір',
    BazarSystemInterfaceMake('', nil, nil, '', '', Entries, Err) and
    (Length(Entries) = 0));

  Check('набір із декларації знову складається',
    BazarSystemInterfaceMake('vyshnia', Apps, Actions, 'vyshneva', 'uk',
      Entries, Err));
  Check('канонічний блок будується',
    BazarSystemInterfaceBlockBuild(Entries, Block, Err));
  Check('блок починається з interface.count=7',
    Copy(Block, 1, 18) = 'interface.count=7' + #10);
  Check('блок називає interface.1=desktop=vyshnia',
    Pos('interface.1=desktop=vyshnia' + #10, Block) > 0);
  Digest := BazarSystemInterfaceBlockDigest(Block);
  Check('digest має форму sha256: + 64 hex',
    (Length(Digest) = 7 + 64) and (Copy(Digest, 1, 7) = 'sha256:'));

  Check('блок розбирається назад',
    BazarSystemInterfaceBlockParse(Block, Parsed, Err));
  Check('розбір дає ті самі записи',
    (Length(Parsed) = 7) and (Parsed[3].Key = 'action.1') and
    (Parsed[3].Value = 'vy_settings:clock'));

  Check('повторний запис блоку байт-у-байт той самий',
    BazarSystemInterfaceBlockBuild(Parsed, Rebuilt, Err) and (Rebuilt = Block));

  { Відмови. }
  BadBlock := Block;
  Delete(BadBlock, 1, Length('interface.count=7' + #10));
  Check('блок без interface.count відхиляється',
    not BazarSystemInterfaceBlockParse(BadBlock, Parsed, Err));
  BadBlock := Block;
  BadBlock := StringReplace(BadBlock, 'interface.4=action.1=vy_settings:clock',
    'interface.4=action.2=vy_settings:clock', []);
  Check('діра в нумерації action.N відхиляється',
    not BazarSystemInterfaceBlockParse(BadBlock, Parsed, Err));
  BadBlock := Block;
  BadBlock := StringReplace(BadBlock, 'interface.5=action.2=vy_fm:open',
    'interface.5=action.2=vy fm:open', []);
  Check('пробіл у значенні відхиляється',
    not BazarSystemInterfaceBlockParse(BadBlock, Parsed, Err));
  SetLength(Parsed, 2);
  Parsed[0].Key := 'theme';
  Parsed[0].Value := 'vyshneva';
  Parsed[1].Key := 'desktop';
  Parsed[1].Value := 'vyshnia';
  Check('неканонічний порядок записів відхиляється',
    not BazarSystemInterfaceBlockBuild(Parsed, Rebuilt, Err));

  { Маніфест покоління з блоком інтерфейсу. }
  EmptyConfig.HasConfig := False;
  SetLength(EmptyConfig.Entries, 0);
  EmptyConfig.BlockText := '';
  EmptyConfig.Digest := '';
  Check('набір із декларації знову складається',
    BazarSystemInterfaceMake('vyshnia', Apps, Actions, 'vyshneva', 'uk',
      Entries, Err));
  Check('маніфест з інтерфейсом будується',
    BazarSystemManifestBuildInterface(FixtureIndex, EmptyConfig, BazarSystemHwNone, Entries,
      1, 0, False, ManifestText, Err));
  Check('маніфест містить interface.count і interface-digest',
    (Pos('interface.count=7' + #10, ManifestText) > 0) and
    (Pos('interface-digest=sha256:', ManifestText) > 0));
  Check('маніфест без інтерфейсу не має ключів interface.*',
    BazarSystemManifestBuildInterface(FixtureIndex, EmptyConfig, BazarSystemHwNone, nil,
      1, 0, False, ManifestText, Err) and
    (Pos('interface.', ManifestText) = 0));
  Check('маніфест з інтерфейсом будується ще раз',
    BazarSystemManifestBuildInterface(FixtureIndex, EmptyConfig, BazarSystemHwNone, Entries,
      1, 0, False, ManifestText, Err));
  Check('маніфест з інтерфейсом розбирається',
    BazarSystemManifestParse(ManifestText, FixtureIndex, Manifest, Err));
  Check('маніфест: HasInterface і шість записів',
    Manifest.HasInterface and (Length(Manifest.InterfaceEntries) = 7) and
    (Manifest.InterfaceEntries[0].Key = 'desktop'));
  Check('блок інтерфейсу виймається з маніфесту',
    BazarSystemInterfaceFromManifest(ManifestText, Parsed, Err) and
    (Length(Parsed) = 7) and (Parsed[6].Value = 'uk'));
  Check('маніфест без interface.* дає порожній набір',
    BazarSystemInterfaceFromManifest(
      'manifest=1'#10'source=bazar-cache'#10'generation=1'#10 +
      'previous=none'#10'package.count=1'#10 +
      'package.1=smoke-1.0-c81b4c1'#10, Parsed, Err) and
    (Length(Parsed) = 0));
  BadBlock := StringReplace(ManifestText, 'interface-digest=sha256:',
    'interface-digest=sha256:00', []);
  Check('підмінений interface-digest відхиляється',
    not BazarSystemInterfaceFromManifest(BadBlock, Parsed, Err));
  BadBlock := StringReplace(ManifestText, 'interface-digest=sha256:' + #10,
    '', []);
  Check('маніфест без interface-digest відхиляється',
    not BazarSystemManifestParse(StringReplace(ManifestText,
      'interface-digest=', 'interface-x=', []), FixtureIndex, Manifest, Err));

  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SYSTEM_INTERFACE_SELFTEST_OK');
end.
