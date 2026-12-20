{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест host-читача пакет╕в (#1654): справжня тека з system.manifest, index.txt, narinfo ╕ NAR
  проходить огляд ╕ потрапля╓ в докази в╕кна; пошкоджена тека ста╓ в╕дмовою з причиною.

  Запуск: vy_install_pkgs_host_selftest --selftest }

program vy_install_pkgs_host_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_sha256, bazar_narinfo, bazar_narinfo_render, bazar_manifest,
  vy_install, vy_install_hw, vy_install_app, vy_install_pkgs, vy_install_pkgs_host;

var
  Failures: Integer = 0;
  Checks: Integer = 0;
  Work: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  try
    if Text <> '' then
      F.WriteBuffer(Text[1], Length(Text));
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

{ Пакет без стиснення: вм╕ст дов╕льний, огляд його не розбира╓. }
procedure MakePkg(const Dir, Name, Body: string; out Id, InfoName: string);
var
  Hex, Info: string;
begin
  Hex := Sha256String(Body);
  Id := Name + '-1.0-' + Copy(Hex, 1, 7);
  WriteText(Dir + PathDelim + 'nar' + PathDelim + Id + '.nar', Body);
  Info := NarInfoRender('/bazar/' + Id, 'nar/' + Id + '.nar', 'none', Hex, Hex, Length(Body), Length(Body), []);
  if Info = '' then
    raise Exception.Create('NarInfoRender в╕дмовив');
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
  Check('ф╕кстура кешу створена', MakeCache(Dir, 1, IdA, IdB));
  Hw := SyntheticVerified;
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('добра тека: пакети доступн╕', Ev.PackagesAvailable and (Ev.PackagesRefusal = ''), Ev.PackagesRefusal);
  Check('добра тека: обидва ID у показ╕', (Pos(IdA, Ev.PackagesSummary) > 0) and (Pos(IdB, Ev.PackagesSummary) > 0));
  WriteLn(StdErr, 'DBG cp ida=', StringCodePage(IdA), ' cp sum=', StringCodePage(Ev.PackagesSummary),
    ' len ida=', Length(IdA), ' len sum=', Length(Ev.PackagesSummary),
    ' default=', DefaultSystemCodePage);
  WriteLn(StdErr, 'DBG pos concat=', Pos(IdA + '  3 К╕Б', Ev.PackagesSummary),
    ' pos lit=', Pos('  3 К╕Б', Ev.PackagesSummary),
    ' pos utf8lit=', Pos(UTF8Encode('  3 К╕Б'), Ev.PackagesSummary),
    ' pos kib=', Pos('К╕Б', Ev.PackagesSummary));
  WriteLn(StdErr, 'DBG sumhead=', Copy(Ev.PackagesSummary, 1, 40));
  Check('добра тека: розм╕ри з narinfo', (Pos(IdA + '  3 К╕Б', Ev.PackagesSummary) > 0) and
    (Pos(IdB + '  5 М╕Б', Ev.PackagesSummary) > 0), Ev.PackagesSummary);
  Check('добра тека: номер покол╕ння з манифеста', Pos('Покол╕ння 1:', Ev.PackagesSummary) = 1);
  { Читач чита╓ теку один раз: зм╕на п╕сля першого запиту не видна. }
  DeleteFile(Dir + PathDelim + 'system.manifest');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('теку прочитано один раз: видалення манифеста не зм╕ню╓ показ', Ev.PackagesAvailable);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('повторне п╕дключення чита╓ теку знову й бачить в╕дсутн╕й манифест',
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
  Check('нема теки: в╕дмова з причиною', (not Ev.PackagesAvailable) and (Ev.PackagesRefusal <> '') and
    (Ev.PackagesSummary = ''));

  Dir := Work + PathDelim + 'garbage';
  MakeCache(Dir, 1, IdA, IdB);
  WriteText(Dir + PathDelim + 'system.manifest', 'це не манифест' + #10);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('см╕ття зам╕сть манифеста: в╕дмова', (not Ev.PackagesAvailable) and (Pos('system.manifest', Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'tampered';
  MakeCache(Dir, 1, IdA, IdB);
  Nar := Dir + PathDelim + 'nar' + PathDelim + IdB + '.nar';
  WriteText(Nar, StringOfChar('c', 5000000));
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('п╕дм╕нений NAR (╕нший вм╕ст того самого розм╕ру): в╕дмова, жодного пакета в показ╕',
    (not Ev.PackagesAvailable) and (Ev.PackagesSummary = '') and (Pos(IdB, Ev.PackagesRefusal) > 0), Ev.PackagesRefusal);

  Dir := Work + PathDelim + 'missing';
  MakeCache(Dir, 1, IdA, IdB);
  DeleteFile(Dir + PathDelim + 'nar' + PathDelim + IdA + '.nar');
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('в╕дсутн╕й NAR: в╕дмова', (not Ev.PackagesAvailable) and (Pos(IdA, Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'again';
  MakeCache(Dir, 1, IdA, IdB);
  InstallerHostBindPackages(Dir);
  InstallerHostBindPackages('');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('порожня тека н╕чого не п╕дключа╓ й не скида╓ попередн╓',
    Ev.PackagesAvailable and (Pos('Покол╕ння 1:', Ev.PackagesSummary) = 1), Ev.PackagesRefusal);
end;

begin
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
