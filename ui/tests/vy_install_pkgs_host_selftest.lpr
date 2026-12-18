{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест host-читача пакет╕в (#1654): справжня тека з system.manifest, index.txt, narinfo ╕ NAR
  проходить огляд ╕ потрапля╓ в докази в╕кна; пошкоджена тека ста╓ в╕дмовою з причиною.

  Запуск: vy_install_pkgs_host_selftest --selftest }

program vy_install_pkgs_host_selftest;

{$mode objfpc}{$H+}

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
    raise Exception.Create('NarInfoRender '#$D7#$A6#$C4#$CD#$CF#$D7#$C9#$D7'');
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
  Check(#$C6#$A6#$CB#$D3#$D4#$D5#$D2#$C1' '#$CB#$C5#$DB#$D5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C1'', MakeCache(Dir, 1, IdA, IdB));
  Hw := SyntheticVerified;
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$C4#$CF#$C2#$D2#$C1' '#$D4#$C5#$CB#$C1': '#$D0#$C1#$CB#$C5#$D4#$C9' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6'', Ev.PackagesAvailable and (Ev.PackagesRefusal = ''), Ev.PackagesRefusal);
  Check(#$C4#$CF#$C2#$D2#$C1' '#$D4#$C5#$CB#$C1': '#$CF#$C2#$C9#$C4#$D7#$C1' ID '#$D5' '#$D0#$CF#$CB#$C1#$DA#$A6'', (Pos(IdA, Ev.PackagesSummary) > 0) and (Pos(IdB, Ev.PackagesSummary) > 0));
  Check(#$C4#$CF#$C2#$D2#$C1' '#$D4#$C5#$CB#$C1': '#$D2#$CF#$DA#$CD#$A6#$D2#$C9' '#$DA' narinfo', (Pos(IdA + '  3 '#$EB#$A6#$E2'', Ev.PackagesSummary) > 0) and
    (Pos(IdB + '  5 '#$ED#$A6#$E2'', Ev.PackagesSummary) > 0), Ev.PackagesSummary);
  Check(#$C4#$CF#$C2#$D2#$C1' '#$D4#$C5#$CB#$C1': '#$CE#$CF#$CD#$C5#$D2' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' '#$DA' '#$CD#$C1#$CE#$C9#$C6#$C5#$D3#$D4#$C1'', Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 1:', Ev.PackagesSummary) = 1);
  { Читач чита╓ теку один раз: зм╕на п╕сля першого запиту не видна. }
  DeleteFile(Dir + PathDelim + 'system.manifest');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D4#$C5#$CB#$D5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA': '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$CD#$C1#$CE#$C9#$C6#$C5#$D3#$D4#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D0#$CF#$CB#$C1#$DA'', Ev.PackagesAvailable);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' '#$DE#$C9#$D4#$C1#$A4' '#$D4#$C5#$CB#$D5' '#$DA#$CE#$CF#$D7#$D5' '#$CA' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$CD#$C1#$CE#$C9#$C6#$C5#$D3#$D4'',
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
  Check(#$CE#$C5#$CD#$C1' '#$D4#$C5#$CB#$C9': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'', (not Ev.PackagesAvailable) and (Ev.PackagesRefusal <> '') and
    (Ev.PackagesSummary = ''));

  Dir := Work + PathDelim + 'garbage';
  MakeCache(Dir, 1, IdA, IdB);
  WriteText(Dir + PathDelim + 'system.manifest', #$C3#$C5' '#$CE#$C5' '#$CD#$C1#$CE#$C9#$C6#$C5#$D3#$D4'' + #10);
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D3#$CD#$A6#$D4#$D4#$D1' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' '#$CD#$C1#$CE#$C9#$C6#$C5#$D3#$D4#$C1': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (not Ev.PackagesAvailable) and (Pos('system.manifest', Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'tampered';
  MakeCache(Dir, 1, IdA, IdB);
  Nar := Dir + PathDelim + 'nar' + PathDelim + IdB + '.nar';
  WriteText(Nar, StringOfChar('c', 5000000));
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' NAR ('#$A6#$CE#$DB#$C9#$CA' '#$D7#$CD#$A6#$D3#$D4' '#$D4#$CF#$C7#$CF' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5'): '#$D7#$A6#$C4#$CD#$CF#$D7#$C1', '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1' '#$D7' '#$D0#$CF#$CB#$C1#$DA#$A6'',
    (not Ev.PackagesAvailable) and (Ev.PackagesSummary = '') and (Pos(IdB, Ev.PackagesRefusal) > 0), Ev.PackagesRefusal);

  Dir := Work + PathDelim + 'missing';
  MakeCache(Dir, 1, IdA, IdB);
  DeleteFile(Dir + PathDelim + 'nar' + PathDelim + IdA + '.nar');
  InstallerHostBindPackages(Dir);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' NAR: '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (not Ev.PackagesAvailable) and (Pos(IdA, Ev.PackagesRefusal) > 0));

  Dir := Work + PathDelim + 'again';
  MakeCache(Dir, 1, IdA, IdB);
  InstallerHostBindPackages(Dir);
  InstallerHostBindPackages('');
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D4#$C5#$CB#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C1#$A4' '#$CA' '#$CE#$C5' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A4'',
    Ev.PackagesAvailable and (Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 1:', Ev.PackagesSummary) = 1), Ev.PackagesRefusal);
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
