{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повний host -> Bazar -> в╕кно шлях для справжнього NAR ╕ сус╕днього narinfo. }

program vy_packages_host_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_scene, vy_wm, vy_ctrl,
  vy_packages, vy_packages_host;

var
  Checks, Failures: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  D: PDialog;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function Dialog(var AWindow: TWm): PDialog;
var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to AWindow.Count - 1 do
    if (AWindow.Win[I].Dlg <> nil) and
       (AWindow.Win[I].Title = #$ED#$C5#$CE#$C5#$C4#$D6#$C5#$D2' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' Bazar') then
      Exit(AWindow.Win[I].Dlg);
end;

function Click(var AWindow: TWm; X, Y: LongInt): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and DlgClick(D^, X, Y);
end;

function StatusContains(var AWindow: TWm; const Needle: string): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and
    ((Pos(Needle, D^.Ctl[13].Text) > 0) or
     (Pos(Needle, D^.Ctl[14].Text) > 0));
end;

procedure InstallThroughWindow(const Root, NarPath: string);
begin
  PackagesSetRoot(Root);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  if D <> nil then
    D^.Ctl[3].Text := NarPath;
  Check(#$D7#$A6#$CB#$CE#$CF' '#$D0#$D2#$C9#$CA#$CE#$D1#$CC#$CF' '#$DB#$CC#$D1#$C8' ' + ExtractFileName(NarPath),
    (D <> nil) and (D^.Ctl[3].Text = NarPath));
  Check(#$CB#$CC#$A6#$CB' "'#$F7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9'" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' '#$C4#$CC#$D1' ' + ExtractFileName(NarPath),
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
end;

procedure RunSelfTest;
begin
  Checks := 0;
  Failures := 0;
  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;
  { Сп╕льний UI-цикл не ма╓ кешового fixture. Тут перев╕ря╓мо справжню
    host-помилку на в╕дсутньому файл╕; real-cache сценар╕╖ запуска╓ Bazar CI. }
  PackagesSetRoot('/__wsm_bazar_host_selftest_store__');
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('host-'#$D7#$A6#$CB#$CE#$CF' Bazar '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', D <> nil);
  if D <> nil then
  begin
    D^.Ctl[3].Text := '/__wsm_bazar_host_selftest_missing__/hodynnyk-1.0.nar';
    Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$C0' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF' '#$D7#$A6#$CB#$CE#$D5'', Click(Wm, 10, 151));
    PackagesTake(Wm, Damage);
    Check(#$D2#$C5#$C1#$CC#$D8#$CE#$C1' host-'#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D3#$D4#$C1#$D4#$D5#$D3#$D5' '#$D7#$A6#$CB#$CE#$C1'',
      StatusContains(Wm, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4''));
  end;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failures);
  if Failures > 0 then
    Halt(1);
end;

var
  GoodRoot, GoodNar, BadHashRoot, BadHashNar,
  BadSizeRoot, BadSizeNar, PackageId: string;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  Checks := 0;
  Failures := 0;
  if ParamCount <> 7 then
  begin
    WriteLn('usage: vy-packages-host-selftest GOOD_ROOT GOOD_NAR BAD_HASH_ROOT BAD_HASH_NAR BAD_SIZE_ROOT BAD_SIZE_NAR PACKAGE_ID');
    Halt(2);
  end;

  GoodRoot := ParamStr(1);
  GoodNar := ParamStr(2);
  BadHashRoot := ParamStr(3);
  BadHashNar := ParamStr(4);
  BadSizeRoot := ParamStr(5);
  BadSizeNar := ParamStr(6);
  PackageId := ParamStr(7);

  if (not DirectoryExists(GoodRoot)) or
     (not DirectoryExists(BadHashRoot)) or
     (not DirectoryExists(BadSizeRoot)) then
  begin
    WriteLn('FAIL  '#$D5#$D3#$A6' '#$D4#$D2#$C9' '#$CB#$CF#$D2#$C5#$CE#$A6' '#$D3#$C8#$CF#$D7#$C9#$DD#$C1' '#$CD#$C1#$C0#$D4#$D8' '#$A6#$D3#$CE#$D5#$D7#$C1#$D4#$C9'');
    Halt(2);
  end;
  if (not FileExists(GoodNar)) or (not FileExists(ChangeFileExt(GoodNar, '.narinfo'))) or
     (not FileExists(BadHashNar)) or (not FileExists(ChangeFileExt(BadHashNar, '.narinfo'))) or
     (not FileExists(BadSizeNar)) or (not FileExists(ChangeFileExt(BadSizeNar, '.narinfo'))) then
  begin
    WriteLn('FAIL  '#$CB#$CF#$D6#$C5#$CE' NAR '#$D0#$CF#$D7#$C9#$CE#$C5#$CE' '#$CD#$C1#$D4#$C9' '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$CA' narinfo');
    Halt(2);
  end;

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;

  InstallThroughWindow(GoodRoot, GoodNar);
  Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$CE#$C1#$D2' '#$DA' '#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CD' narinfo '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CF' '#$DE#$C5#$D2#$C5#$DA' host-'#$D7#$A6#$CB#$CE#$CF'',
    StatusContains(Wm, #$F7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CF':'));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$D0#$C1#$CB#$C5#$D4' '#$A4' '#$D5' '#$D3#$C8#$CF#$D7#$C9#$DD#$A6'',
    FileExists(IncludeTrailingPathDelimiter(GoodRoot) +
      PackageId + DirectorySeparator + 'package.card'));

  InstallThroughWindow(BadHashRoot, BadHashNar);
  Check(#$D0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' NarHash '#$D7#$C9#$C4#$CE#$CF' '#$D5' '#$D7#$A6#$CB#$CE#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' host-'#$C1#$C4#$C1#$D0#$D4#$C5#$D2#$C1'',
    StatusContains(Wm, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4'') and
    StatusContains(Wm, 'NarHash'));
  Check(#$D0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' NarHash '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C9#$D7' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$C1#$CB#$C5#$D4#$C1'',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadHashRoot) + PackageId));

  InstallThroughWindow(BadSizeRoot, BadSizeNar);
  Check(#$D0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' NarSize '#$D7#$C9#$C4#$CE#$CF' '#$D5' '#$D7#$A6#$CB#$CE#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' host-'#$C1#$C4#$C1#$D0#$D4#$C5#$D2#$C1'',
    StatusContains(Wm, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4'') and
    StatusContains(Wm, 'NarSize'));
  Check(#$D0#$A6#$C4#$CD#$A6#$CE#$C5#$CE#$C9#$CA' NarSize '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C9#$D7' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$C1#$CB#$C5#$D4#$C1'',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadSizeRoot) + PackageId));

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failures);
  if Failures > 0 then
    Halt(1);
end.
