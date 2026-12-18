{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест пакет╕в покол╕ння у в╕кн╕ ╕нсталятора (#1654): зв╕т провайдера, нормал╕зац╕я,
  текст, докази й справжн╕й д╕алог кроку "Згода".

  Запуск: vy_install_pkgs_selftest --selftest }

program vy_install_pkgs_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_install_pkgs, vy_install_app, vy_install_dlg;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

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

var
  GRep: TPkgReport;

procedure SrcGlobal(out R: TPkgReport);
begin
  R := GRep;
end;

function Good: TPkgReport;
begin
  PkgClear(Result);
  Result.Available := True;
  Result.Generation := 33;
  Result.Count := 3;
  Result.Items[0].Id := 'bazar-0.1.0-cf9ad0f';
  Result.Items[0].Size := 2531696;
  Result.Items[1].Id := 'fpc-3.3.1-a1739be';
  Result.Items[1].Size := 445483000;
  Result.Items[2].Id := 'vyshnia-0.1.0-b83cb8c';
  Result.Items[2].Size := 4154952;
end;

function Refused(const R: TPkgReport): Boolean;
var
  C: TPkgReport;
begin
  C := R;
  PkgSettle(C);
  Result := (not C.Available) and (C.Refusal <> '') and (C.Count = 0);
end;

function DialogText(const Dlg: TDialog): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[I].Kind = ckLabel then
      Result := Result + Dlg.Ctl[I].Text + #10;
end;

procedure TestSizes;
begin
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 0 '#$C2#$C1#$CA#$D4#$A6#$D7'', PkgSizeText(0) = '0 '#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1 '#$C2#$C1#$CA#$D4'', PkgSizeText(1) = '1 '#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1023 '#$C2#$C1#$CA#$D4#$C9'', PkgSizeText(1023) = '1023 '#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1024 '#$C3#$C5' 1 '#$EB#$A6#$E2'', PkgSizeText(1024) = '1 '#$EB#$A6#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1025 '#$CF#$CB#$D2#$D5#$C7#$CC#$C0#$A4#$D4#$D8#$D3#$D1' '#$D7#$C7#$CF#$D2#$D5'', PkgSizeText(1025) = '2 '#$EB#$A6#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1 '#$ED#$A6#$E2'', PkgSizeText(1024 * 1024) = '1 '#$ED#$A6#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 445483000 '#$C3#$C5' 425 '#$ED#$A6#$E2'', PkgSizeText(445483000) = '425 '#$ED#$A6#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': 1 '#$E7#$A6#$E2'', PkgSizeText(Int64(1024) * 1024 * 1024) = '1 '#$E7#$A6#$E2'');
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C5' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CD'', PkgSizeText(-5) = '0 '#$E2'');
end;

procedure TestNormalize;
var
  R, C: TPkgReport;
begin
  C := Good;
  PkgSettle(C);
  Check(#$C4#$CF#$C2#$D2#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CD'', C.Available and (C.Refusal = '') and (C.Count = 3));
  PkgClear(R);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$D7#$A6#$D4' '#$C3#$C5' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'', Refused(R));
  R := Good;
  R.Available := False;
  C := R;
  PkgSettle(C);
  Check('Available=False '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'', C.Refusal <> '');
  R.Refusal := #$CE#$CF#$D3#$A6#$CA' '#$CE#$C5' '#$D7#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF'';
  C := R;
  PkgSettle(C);
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', C.Refusal = #$CE#$CF#$D3#$A6#$CA' '#$CE#$C5' '#$D7#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF'');
  Check(#$D0#$D2#$C9' '#$D7#$A6#$C4#$CD#$CF#$D7#$A6' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CF#$DE#$C9#$DD#$C5#$CE#$CF'', C.Count = 0);
  R := Good; R.Generation := 0;
  Check(#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 0 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Count := 0;
  Check('Available '#$C2#$C5#$DA' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Count := PkgItemMax + 1;
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D0#$CF#$CE#$C1#$C4' '#$CC#$A6#$CD#$A6#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Id := '';
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Id := 'a b-1.0-1234567';
  Check(#$D0#$D2#$CF#$C2#$A6#$CC' '#$D7' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Id := 'x' + #10 + 'yyyyyyyy';
  Check(#$CB#$C5#$D2#$D5#$D7#$C1#$CC#$D8#$CE#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Id := 'ab';
  Check(#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Size := 0;
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' 0 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[1].Size := Int64(5) * 1024 * 1024 * 1024;
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D0#$CF#$CE#$C1#$C4' 4 '#$E7#$A6#$E2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
  R := Good; R.Items[2].Id := R.Items[0].Id;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' ID '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Refused(R));
end;

procedure TestSummary;
var
  S: string;
  R: TPkgReport;
  I: LongInt;
begin
  S := PkgSummaryText(Good, 7);
  Check(#$D4#$C5#$CB#$D3#$D4': '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$DA' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1#$CD', '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$C0' '#$CA' '#$D3#$D5#$CD#$CF#$C0'',
    Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 33: '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' 3, '#$D2#$C1#$DA#$CF#$CD' 432 '#$ED#$A6#$E2'', S) = 1, S);
  Check(#$D4#$C5#$CB#$D3#$D4': '#$CB#$CF#$D6#$C5#$CE' '#$D0#$C1#$CB#$C5#$D4' '#$CF#$CB#$D2#$C5#$CD#$C9#$CD' '#$D2#$D1#$C4#$CB#$CF#$CD'',
    (Pos(#10 + 'bazar-0.1.0-cf9ad0f  3 '#$ED#$A6#$E2'', S) > 0) and (Pos(#10 + 'fpc-3.3.1-a1739be  425 '#$ED#$A6#$E2'', S) > 0));
  Check(#$D4#$C5#$CB#$D3#$D4': '#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$D1#$CB' '#$D5' '#$DA#$D7#$A6#$D4#$A6'', Pos('bazar', S) < Pos('fpc', S));
  R := Good;
  R.Items[0].Size := 0;
  Check(#$D4#$C5#$CB#$D3#$D4': '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4'', PkgSummaryText(R, 7) = '');
  PkgClear(R);
  Check(#$D4#$C5#$CB#$D3#$D4': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$D7#$A6#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4'', PkgSummaryText(R, 7) = '');
  S := PkgSummaryText(Good, 1);
  Check(#$D4#$C5#$CB#$D3#$D4': '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$DA#$D7#$CF#$C4#$C9#$D4#$D8#$D3#$D1' '#$C4#$CF' "'#$DD#$C5' N"', Pos('...'#$DD#$C5' 2', S) > 0, S);
  S := PkgSummaryText(Good, 0);
  Check(#$D4#$C5#$CB#$D3#$D4': '#$C2#$C5#$DA' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$CC#$C9#$DB#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'', (Pos(#10, S) = 0) and (S <> ''));
  R := Good;
  R.Count := PkgItemMax;
  for I := 0 to PkgItemMax - 1 do
  begin
    R.Items[I].Id := 'pkg' + IntToStr(1000 + I) + '-1.0-abcdef' + IntToStr(I mod 10);
    R.Items[I].Size := 1000;
  end;
  Check(#$D4#$C5#$CB#$D3#$D4': 256 '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$D0#$D2#$CF#$C8#$CF#$C4#$D1#$D4#$D8'', Pos(#$D0#$C1#$CB#$C5#$D4#$A6#$D7' 256', PkgSummaryText(R, 3)) > 0);
  R.Count := PkgItemMax + 1;
  Check(#$D4#$C5#$CB#$D3#$D4': 257 '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$C3#$C5' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', Refused(R) and (PkgSummaryText(R, 3) = ''));
end;

procedure TestEvidence;
var
  Ev: TInstallerEvidence;
  R: TPkgReport;
begin
  InstallerEvidenceClear(Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1'', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  InstallerAppEvidenceFromPackages(nil, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C2#$C5#$DA' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD#$C9'', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C4#$CF#$C2#$D2#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$DA#$C1#$D0#$CF#$D7#$CE#$C0#$A4' '#$D0#$CF#$CB#$C1#$DA'', Ev.PackagesAvailable and (Ev.PackagesRefusal = '') and
    (Pos('fpc-3.3.1-a1739be', Ev.PackagesSummary) > 0));
  R := Good;
  R.Items[0].Size := 0;
  GRep := R;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$CE#$C5#$C4#$A6#$CA#$D3#$CE#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$D3#$D4#$C1#$A4' '#$D7#$A6#$C4#$CD#$CF#$D7#$CF#$C0' '#$CA' '#$CF#$DE#$C9#$DD#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal <> ''));
end;

procedure TestWindowEvidence;
var
  Ev: TInstallerEvidence;
  Hw: THwSnapshot;
begin
  Hw := SyntheticVerified;
  InstallerAppSetPackageSource(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D7#$A6#$CB#$CE#$CF': '#$C2#$C5#$DA' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$C2#$C5#$DA' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7'', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
  GRep := Good;
  InstallerAppSetPackageSource(@SrcGlobal);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D7#$A6#$CB#$CE#$CF': '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C5#$D3#$D5#$D4#$D8' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'', Ev.PackagesAvailable and
    (Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 33', Ev.PackagesSummary) = 1));
  Check(#$D7#$A6#$CB#$CE#$CF': '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CC#$C9#$DB#$C9#$CC#$C9#$D3#$D8'', Ev.ReportPresent and (Ev.ReportId = Hw.ReportId));
  InstallerAppSetPackageSource(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check(#$D7#$A6#$CB#$CE#$CF': '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$DA#$CE#$CF#$D7#$D5' '#$CE#$C5#$CD#$C1'', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
end;

procedure TestDialog;
var
  Dlg: TDialog;
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
  Base, T: string;
  Allows: Boolean;
begin
  Hw := SyntheticVerified;
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Allows := InstallerStepAllowsNext(isConsent, Hw, Ev);
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  Base := DialogText(Dlg);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$C2#$C5#$DA' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$D0#$D2#$CF' '#$D0#$C1#$CB#$C5#$D4#$C9'', (Pos(#$F0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1'', Base) = 0) and (Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1'', Base) = 0));
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$DA#$C7#$CF#$C4#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1'', Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' 33', T) > 0, T);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$DA#$C7#$CF#$C4#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$C1#$CB#$C5#$D4' fpc '#$DA' '#$D2#$CF#$DA#$CD#$A6#$D2#$CF#$CD'', Pos('fpc-3.3.1-a1739be  425 '#$ED#$A6#$E2'', T) > 0, T);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D2#$C5#$DB#$D4#$C1' '#$CB#$D2#$CF#$CB#$D5' '#$CE#$C5' '#$DA#$CE#$C9#$CB#$CC#$C1'', Pos(#$FA#$C7#$CF#$C4#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'', T) > 0);
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Ev.PackagesRefusal := #$CE#$CF#$D3#$A6#$CA' '#$CE#$C5' '#$D7#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF'';
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' '#$D3#$D0#$C9#$D3#$CB#$D5'', (Pos(#$F0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1'', T) > 0) and
    (Pos(#$CE#$CF#$D3#$A6#$CA' '#$CE#$C5' '#$D7#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF'', T) > 0) and (Pos(#$F0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1'', T) = 0), T);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D0#$CF#$CB#$C1#$DA' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$C4#$CF#$DA#$D7#$A6#$CC' '#$CB#$D2#$CF#$CB#$D5' "'#$E4#$C1#$CC#$A6'"',
    InstallerStepAllowsNext(isConsent, Hw, Ev) = Allows);
end;

begin
  TestSizes;
  TestNormalize;
  TestSummary;
  TestEvidence;
  TestWindowEvidence;
  TestDialog;
  WriteLn(Checks, ' checks, ', Failures, ' failures');
  if Failures <> 0 then
    Halt(1);
  WriteLn('INSTALL_PKGS_SELFTEST_OK');
end.
