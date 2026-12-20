{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест пакет╕в покол╕ння у в╕кн╕ ╕нсталятора (#1654): зв╕т провайдера, нормал╕зац╕я,
  текст, докази й справжн╕й д╕алог кроку "Згода".

  Запуск: vy_install_pkgs_selftest --selftest }

program vy_install_pkgs_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check('розм╕р: 0 байт╕в', PkgSizeText(0) = '0 Б');
  Check('розм╕р: 1 байт', PkgSizeText(1) = '1 Б');
  Check('розм╕р: 1023 байти', PkgSizeText(1023) = '1023 Б');
  Check('розм╕р: 1024 це 1 К╕Б', PkgSizeText(1024) = '1 К╕Б');
  Check('розм╕р: 1025 округлю╓ться вгору', PkgSizeText(1025) = '2 К╕Б');
  Check('розм╕р: 1 М╕Б', PkgSizeText(1024 * 1024) = '1 М╕Б');
  Check('розм╕р: 445483000 це 425 М╕Б', PkgSizeText(445483000) = '425 М╕Б');
  Check('розм╕р: 1 Г╕Б', PkgSizeText(Int64(1024) * 1024 * 1024) = '1 Г╕Б');
  Check('розм╕р: в╕д''╓мне не лиша╓ться в╕д''╓мним', PkgSizeText(-5) = '0 Б');
end;

procedure TestNormalize;
var
  R, C: TPkgReport;
begin
  C := Good;
  PkgSettle(C);
  Check('добрий зв╕т лиша╓ться доступним', C.Available and (C.Refusal = '') and (C.Count = 3));
  PkgClear(R);
  Check('порожн╕й зв╕т це в╕дмова з причиною', Refused(R));
  R := Good;
  R.Available := False;
  C := R;
  PkgSettle(C);
  Check('Available=False без причини отриму╓ причину', C.Refusal <> '');
  R.Refusal := 'нос╕й не вставлено';
  C := R;
  PkgSettle(C);
  Check('причина джерела збер╕га╓ться', C.Refusal = 'нос╕й не вставлено');
  Check('при в╕дмов╕ список очищено', C.Count = 0);
  R := Good; R.Generation := 0;
  Check('покол╕ння 0 в╕дхиля╓ться', Refused(R));
  R := Good; R.Count := 0;
  Check('Available без пакет╕в в╕дхиля╓ться', Refused(R));
  R := Good; R.Count := PkgItemMax + 1;
  Check('к╕льк╕сть понад л╕м╕т в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Id := '';
  Check('порожн╕й ID в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Id := 'a b-1.0-1234567';
  Check('проб╕л в ID в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Id := 'x' + #10 + 'yyyyyyyy';
  Check('керувальний символ в ID в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Id := 'ab';
  Check('закороткий ID в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Size := 0;
  Check('розм╕р 0 в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[1].Size := Int64(5) * 1024 * 1024 * 1024;
  Check('розм╕р понад 4 Г╕Б в╕дхиля╓ться', Refused(R));
  R := Good; R.Items[2].Id := R.Items[0].Id;
  Check('повторний ID в╕дхиля╓ться', Refused(R));
end;

procedure TestSummary;
var
  S: string;
  R: TPkgReport;
  I: LongInt;
begin
  S := PkgSummaryText(Good, 7);
  Check('текст: заголовок з покол╕нням, к╕льк╕стю й сумою',
    Pos('Покол╕ння 33: пакет╕в 3, разом 432 М╕Б', S) = 1, S);
  Check('текст: кожен пакет окремим рядком',
    (Pos(#10 + 'bazar-0.1.0-cf9ad0f  3 М╕Б', S) > 0) and (Pos(#10 + 'fpc-3.3.1-a1739be  425 М╕Б', S) > 0));
  Check('текст: порядок пакет╕в як у зв╕т╕', Pos('bazar', S) < Pos('fpc', S));
  R := Good;
  R.Items[0].Size := 0;
  Check('текст: нед╕йсний зв╕т да╓ порожн╕й текст', PkgSummaryText(R, 7) = '');
  PkgClear(R);
  Check('текст: порожн╕й зв╕т да╓ порожн╕й текст', PkgSummaryText(R, 7) = '');
  S := PkgSummaryText(Good, 1);
  Check('текст: обмеження рядк╕в зводиться до "ще N"', Pos('...ще 2', S) > 0, S);
  S := PkgSummaryText(Good, 0);
  Check('текст: без рядк╕в лише заголовок', (Pos(#10, S) = 0) and (S <> ''));
  R := Good;
  R.Count := PkgItemMax;
  for I := 0 to PkgItemMax - 1 do
  begin
    R.Items[I].Id := 'pkg' + IntToStr(1000 + I) + '-1.0-abcdef' + IntToStr(I mod 10);
    R.Items[I].Size := 1000;
  end;
  Check('текст: 256 пакет╕в проходять', Pos('пакет╕в 256', PkgSummaryText(R, 3)) > 0);
  R.Count := PkgItemMax + 1;
  Check('текст: 257 пакет╕в це в╕дмова', Refused(R) and (PkgSummaryText(R, 3) = ''));
end;

procedure TestEvidence;
var
  Ev: TInstallerEvidence;
  R: TPkgReport;
begin
  InstallerEvidenceClear(Ev);
  Check('докази: за замовчуванням пакет╕в нема', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  InstallerAppEvidenceFromPackages(nil, Ev);
  Check('докази: без джерела лишаються порожн╕ми', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check('докази: добрий зв╕т заповню╓ показ', Ev.PackagesAvailable and (Ev.PackagesRefusal = '') and
    (Pos('fpc-3.3.1-a1739be', Ev.PackagesSummary) > 0));
  R := Good;
  R.Items[0].Size := 0;
  GRep := R;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check('докази: нед╕йсний зв╕т ста╓ в╕дмовою й очища╓ список', (not Ev.PackagesAvailable) and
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
  Check('в╕кно: без джерела докази без пакет╕в', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
  GRep := Good;
  InstallerAppSetPackageSource(@SrcGlobal);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('в╕кно: докази несуть пакети п╕дключеного джерела', Ev.PackagesAvailable and
    (Pos('Покол╕ння 33', Ev.PackagesSummary) = 1));
  Check('в╕кно: докази обладнання лишились', Ev.ReportPresent and (Ev.ReportId = Hw.ReportId));
  InstallerAppSetPackageSource(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('в╕кно: п╕сля в╕дключення пакет╕в знову нема', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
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
  Check('д╕алог: без джерела н╕чого про пакети', (Pos('Пакет╕в нема', Base) = 0) and (Pos('Покол╕ння', Base) = 0));
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('д╕алог: згода показу╓ покол╕ння', Pos('Покол╕ння 33', T) > 0, T);
  Check('д╕алог: згода показу╓ пакет fpc з розм╕ром', Pos('fpc-3.3.1-a1739be  425 М╕Б', T) > 0, T);
  Check('д╕алог: решта кроку не зникла', Pos('Згода (перегляд', T) > 0);
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Ev.PackagesRefusal := 'нос╕й не вставлено';
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('д╕алог: в╕дмова показу╓ причину зам╕сть списку', (Pos('Пакет╕в нема', T) > 0) and
    (Pos('нос╕й не вставлено', T) > 0) and (Pos('Покол╕ння', T) = 0), T);
  Check('д╕алог: показ пакет╕в не зм╕ню╓ дозв╕л кроку "Дал╕"',
    InstallerStepAllowsNext(isConsent, Hw, Ev) = Allows);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
