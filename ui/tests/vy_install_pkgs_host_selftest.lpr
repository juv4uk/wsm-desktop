{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест host-читача пакетів (#1654): справжня тека з system.manifest, index.txt, narinfo і NAR
  проходить огляд і потрапляє в докази вікна; пошкоджена тека стає відмовою з причиною.

  Запуск: vy_install_pkgs_host_selftest --selftest }

program vy_install_pkgs_host_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_sha256, bazar_narinfo, bazar_narinfo_render, bazar_manifest,
  vy_install, vy_install_hw, vy_install_app, vy_install_pkgs, vy_install_pkgs_host;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;
  Work: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
  Bytes: UTF8String;
begin
  ForceDirectories(ExtractFileDir(Path));
  Bytes := UTF8Encode(Text);
  F := TFileStream.Create(Path, fmCreate);
  try
    if Bytes <> '' then
      F.WriteBuffer(Bytes[1], Length(Bytes));
  finally
    F.Free;
  end;
end;

procedure RemoveTree(const Dir: string);
var
  R: TSearchRec;
begin
  if FindFirst(Dir + PathDelim + '*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name <> '.') and (R.Name <> '..') then
      begin
        if (R.Attr and faDirectory) <> 0 then
          RemoveTree(Dir + PathDelim + R.Name)
        else
          DeleteFile(Dir + PathDelim + R.Name);
      end;
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  RemoveDir(Dir);
end;

{ Пакет без стиснення: вміст довільний, огляд його не розбирає. }
procedure MakePkg(const Dir, Name, Body: string; out Id, InfoName: string);
var
  Hex, Info: string;
begin
  Hex := Sha256String(Body);
  Id := Name + '-1.0-' + Copy(Hex, 1, 7);
  WriteText(Dir + PathDelim + 'nar' + PathDelim + Id + '.nar', Body);
  Info := NarInfoRender('/bazar/' + Id, 'nar/' + Id + '.nar', 'none', Hex, Hex, Length(Body), Length(Body), []);
  if Info = '' then
    raise Exception.Create('NarInfoRender відмовив');
  InfoName := Copy(NarInfoHashNixBase32(Hex), 1, 32) + '.narinfo';
  WriteText(Dir + PathDelim + InfoName, Info);
end;

function MakeCache(const Dir: string; Generation: Int64; out IdA, IdB: string): Boolean;
var
  InfoA, InfoB, Index, Text, Err: string;
  Sel: array of string;
  M: TBazarManifest;
begin
  MakePkg(Dir, 'alpha', StringOfChar('a', 3000), IdA, InfoA);
  MakePkg(Dir, 'beta', StringOfChar('b', 5000000), IdB, InfoB);
  Index := IdA + ' ' + InfoA + #10 + IdB + ' ' + InfoB + #10;
  WriteText(Dir + PathDelim + 'index.txt', Index);
  SetLength(Sel, 2);
  Sel[0] := IdA;
  Sel[1] := IdB;
  Result := BazarManifestFromIndex(Index, Generation, 'none', Sel, M, Err) and
    BazarManifestRender(M, Text, Err);
  if Result then
    WriteText(Dir + PathDelim + 'system.manifest', Text);
end;

procedure TestGood;
var
  Dir, IdA, IdB: string;
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Dir := Work + PathDelim + 'good';
  Check('фікстура кешу створена', MakeCache(Dir, 1, IdA, IdB));
  Hw := SyntheticVerified;
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('добра тека: пакети доступні', Ev.PackagesAvailable and (Ev.PackagesRefusal = ''), Ev.PackagesRefusal);
  Check('добра тека: обидва ID у показі', (Pos(IdA, Ev.PackagesSummary) > 0) and (Pos(IdB, Ev.PackagesSummary) > 0));
  Check('добра тека: розміри з narinfo', (Pos(IdA + '  3 КіБ', Ev.PackagesSummary) > 0) and
    (Pos(IdB + '  5 МіБ', Ev.PackagesSummary) > 0), Ev.PackagesSummary);
  Check('добра тека: номер покоління з манифеста', Pos('Покоління 1:', Ev.PackagesSummary) = 1);
  { Читач читає теку один раз: зміна після першого запиту не видна. }
  DeleteFile(Dir + PathDelim + 'system.manifest');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('теку прочитано один раз: видалення манифеста не змінює показ', Ev.PackagesAvailable);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('повторне підключення читає теку знову й бачить відсутній манифест',
    (not Ev.PackagesAvailable) and (Pos('system.manifest', Ev.PackagesRefusal) > 0), Ev.PackagesRefusal);
end;

procedure TestBroken;
var
  Dir, IdA, IdB, Nar: string;
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Hw := SyntheticVerified;
  InstallerHostBindPackages(Work + PathDelim + 'nonexistent');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('нема теки: відмова з причиною', (not Ev.PackagesAvailable) and (Ev.PackagesRefusal <> '') and
    (Ev.PackagesSummary = ''));

  Dir := Work + PathDelim + 'garbage';
  MakeCache(Dir, 1, IdA, IdB);
  WriteText(Dir + PathDelim + 'system.manifest', 'це не манифест' + #10);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('сміття замість манифеста: відмова', (not Ev.PackagesAvailable) and (Pos('system.manifest', Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'tampered';
  MakeCache(Dir, 1, IdA, IdB);
  Nar := Dir + PathDelim + 'nar' + PathDelim + IdB + '.nar';
  WriteText(Nar, StringOfChar('c', 5000000));
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('підмінений NAR (інший вміст того самого розміру): відмова, жодного пакета в показі',
    (not Ev.PackagesAvailable) and (Ev.PackagesSummary = '') and (Pos(IdB, Ev.PackagesRefusal) > 0), Ev.PackagesRefusal);

  Dir := Work + PathDelim + 'missing';
  MakeCache(Dir, 1, IdA, IdB);
  DeleteFile(Dir + PathDelim + 'nar' + PathDelim + IdA + '.nar');
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('відсутній NAR: відмова', (not Ev.PackagesAvailable) and (Pos(IdA, Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'again';
  MakeCache(Dir, 1, IdA, IdB);
  InstallerHostBindPackages(Dir);
  InstallerHostBindPackages('');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('порожня тека нічого не підключає й не скидає попереднє',
    Ev.PackagesAvailable and (Pos('Покоління 1:', Ev.PackagesSummary) = 1), Ev.PackagesRefusal);
end;

begin
  { Внутрішній текст самотесту - UTF-8. Локаль ранера
    не гарантує цієї сторінки: cwstring віддає CP_NONE для uk_UA.KOI8-U, і тоді
    конкатенація літерала з рядком CP_NONE перекодовує байти й Pos не знаходить
    текст. Фіксуємо сторінку явно, щоб результат не залежав від локалі. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Work := GetTempDir(False) + 'vy_pkgs_host_' + IntToStr(GetProcessID);
  RemoveTree(Work);
  ForceDirectories(Work);
  try
    TestGood;
    TestBroken;
  finally
    InstallerAppSetPackageSource(nil);
    RemoveTree(Work);
  end;
  WriteLn(Checks, ' checks, ', Failures, ' failures');
  if Failures <> 0 then
    Halt(1);
  WriteLn('INSTALL_PKGS_HOST_SELFTEST_OK');
end.
