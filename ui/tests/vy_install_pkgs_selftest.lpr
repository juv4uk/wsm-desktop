{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест пакетів покоління у вікні інсталятора (#1654): звіт провайдера, нормалізація,
  текст, докази й справжній діалог кроку «Згода».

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

function Good: TPkgReport;
begin
  PkgClear(Result);
  Result.Available := True;
  Result.Generation := 33;
  SetLength(Result.Items, 3);
  Result.Items[0].Id := 'bazar-0.1.0-cf9ad0f';
  Result.Items[0].Size := 2531696;
  Result.Items[1].Id := 'fpc-3.3.1-a1739be';
  Result.Items[1].Size := 445483000;
  Result.Items[2].Id := 'vyshnia-0.1.0-b83cb8c';
  Result.Items[2].Size := 4154952;
end;

function Refused(const R: TPkgReport): Boolean;
begin
  Result := (not PkgNormalize(R).Available) and (PkgNormalize(R).Refusal <> '');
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
  Check('розмір: 0 байтів', PkgSizeText(0) = '0 Б');
  Check('розмір: 1 байт', PkgSizeText(1) = '1 Б');
  Check('розмір: 1023 байти', PkgSizeText(1023) = '1023 Б');
  Check('розмір: 1024 це 1 КіБ', PkgSizeText(1024) = '1 КіБ');
  Check('розмір: 1025 округлюється вгору', PkgSizeText(1025) = '2 КіБ');
  Check('розмір: 1 МіБ', PkgSizeText(1024 * 1024) = '1 МіБ');
  Check('розмір: 445483000 це 425 МіБ', PkgSizeText(445483000) = '425 МіБ');
  Check('розмір: 1 ГіБ', PkgSizeText(Int64(1024) * 1024 * 1024) = '1 ГіБ');
  Check('розмір: від’ємне не лишається від’ємним', PkgSizeText(-5) = '0 Б');
end;

procedure TestNormalize;
var
  R: TPkgReport;
begin
  Check('добрий звіт лишається доступним', PkgNormalize(Good).Available and (PkgNormalize(Good).Refusal = ''));
  PkgClear(R);
  Check('порожній звіт це відмова з причиною', Refused(R));
  R := Good;
  R.Available := False;
  Check('Available=False без причини отримує причину', PkgNormalize(R).Refusal <> '');
  R.Refusal := 'носій не вставлено';
  Check('причина провайдера зберігається', PkgNormalize(R).Refusal = 'носій не вставлено');
  Check('при відмові список очищено', Length(PkgNormalize(R).Items) = 0);
  R := Good; R.Generation := 0;
  Check('покоління 0 відхиляється', Refused(R));
  R := Good; SetLength(R.Items, 0);
  Check('Available без пакетів відхиляється', Refused(R));
  R := Good; R.Items[1].Id := '';
  Check('порожній ID відхиляється', Refused(R));
  R := Good; R.Items[1].Id := 'a b-1.0-1234567';
  Check('пробіл в ID відхиляється', Refused(R));
  R := Good; R.Items[1].Id := 'x' + #10 + 'yyyyyyyy';
  Check('керувальний символ в ID відхиляється', Refused(R));
  R := Good; R.Items[1].Id := 'ab';
  Check('задовгий/закороткий ID відхиляється', Refused(R));
  R := Good; R.Items[1].Size := 0;
  Check('розмір 0 відхиляється', Refused(R));
  R := Good; R.Items[1].Size := Int64(5) * 1024 * 1024 * 1024;
  Check('розмір понад 4 ГіБ відхиляється', Refused(R));
  R := Good; R.Items[2].Id := R.Items[0].Id;
  Check('повторний ID відхиляється', Refused(R));
end;

procedure TestSummary;
var
  S: string;
  R: TPkgReport;
  I: LongInt;
begin
  S := PkgSummaryText(Good, 7);
  Check('текст: заголовок з поколінням, кількістю й сумою',
    Pos('Покоління 33: пакетів 3, разом 432 МіБ', S) = 1, S);
  Check('текст: кожен пакет окремим рядком',
    (Pos(#10 + 'bazar-0.1.0-cf9ad0f  3 МіБ', S) > 0) and (Pos(#10 + 'fpc-3.3.1-a1739be  425 МіБ', S) > 0));
  Check('текст: порядок пакетів як у звіті', Pos('bazar', S) < Pos('fpc', S));
  R := Good;
  R.Items[0].Size := 0;
  Check('текст: недійсний звіт дає порожній текст', PkgSummaryText(R, 7) = '');
  PkgClear(R);
  Check('текст: порожній звіт дає порожній текст', PkgSummaryText(R, 7) = '');
  S := PkgSummaryText(Good, 1);
  Check('текст: обмеження рядків зводиться до «ще N»', Pos('…ще 2', S) > 0, S);
  S := PkgSummaryText(Good, 0);
  Check('текст: без рядків лише заголовок', (Pos(#10, S) = 0) and (S <> ''));
  R := Good;
  SetLength(R.Items, PkgItemMax);
  for I := 0 to PkgItemMax - 1 do
  begin
    R.Items[I].Id := 'pkg' + IntToStr(1000 + I) + '-1.0-abcdef' + IntToStr(I mod 10);
    R.Items[I].Size := 1000;
  end;
  Check('текст: 256 пакетів проходять', Pos('пакетів 256', PkgSummaryText(R, 3)) > 0);
  SetLength(R.Items, PkgItemMax + 1);
  R.Items[PkgItemMax].Id := 'extra-1.0-abcdef0';
  R.Items[PkgItemMax].Size := 1000;
  Check('текст: 257 пакетів це відмова', Refused(R));
end;

procedure TestEvidence;
var
  Ev: TInstallerEvidence;
  P: TStaticPkgProvider;
  R: TPkgReport;
begin
  InstallerEvidenceClear(Ev);
  Check('докази: за замовчуванням пакетів нема', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  InstallerAppEvidenceFromPackages(nil, Ev);
  Check('докази: без провайдера лишаються порожніми', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''));
  P := TStaticPkgProvider.Create(Good);
  try
    InstallerAppEvidenceFromPackages(P, Ev);
    Check('докази: добрий звіт заповнює показ', Ev.PackagesAvailable and (Ev.PackagesRefusal = '') and
      (Pos('fpc-3.3.1-a1739be', Ev.PackagesSummary) > 0));
  finally
    P.Free;
  end;
  R := Good;
  R.Items[0].Size := 0;
  P := TStaticPkgProvider.Create(R);
  try
    InstallerAppEvidenceFromPackages(P, Ev);
    Check('докази: недійсний звіт стає відмовою й очищає список', (not Ev.PackagesAvailable) and
      (Ev.PackagesSummary = '') and (Ev.PackagesRefusal <> ''));
  finally
    P.Free;
  end;
end;

procedure TestWindowEvidence;
var
  Ev: TInstallerEvidence;
  Hw: THwSnapshot;
  P: TStaticPkgProvider;
begin
  Hw := SyntheticVerified;
  InstallerAppSetPackageProvider(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('вікно: без провайдера докази без пакетів', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
  P := TStaticPkgProvider.Create(Good);
  try
    InstallerAppSetPackageProvider(P);
    InstallerAppEvidenceCurrent(Hw, Ev);
    Check('вікно: докази несуть пакети підключеного провайдера', Ev.PackagesAvailable and
      (Pos('Покоління 33', Ev.PackagesSummary) = 1));
    Check('вікно: докази обладнання лишились', Ev.ReportPresent and (Ev.ReportId = Hw.ReportId));
  finally
    InstallerAppSetPackageProvider(nil);
    P.Free;
  end;
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('вікно: після відключення пакетів знову нема', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''));
end;

procedure TestDialog;
var
  Dlg: TDialog;
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
  P: TStaticPkgProvider;
  Base, T: string;
  Allows: Boolean;
begin
  Hw := SyntheticVerified;
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Allows := InstallerStepAllowsNext(isConsent, Hw, Ev);
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  Base := DialogText(Dlg);
  Check('діалог: без провайдера нічого про пакети', (Pos('Пакетів нема', Base) = 0) and (Pos('Покоління', Base) = 0));
  P := TStaticPkgProvider.Create(Good);
  try
    InstallerAppEvidenceFromPackages(P, Ev);
  finally
    P.Free;
  end;
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('діалог: згода показує покоління', Pos('Покоління 33', T) > 0, T);
  Check('діалог: згода показує пакет fpc з розміром', Pos('fpc-3.3.1-a1739be  425 МіБ', T) > 0, T);
  Check('діалог: решта кроку не зникла', Pos('Згода (перегляд', T) > 0);
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Ev.PackagesRefusal := 'носій не вставлено';
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('діалог: відмова показує причину замість списку', (Pos('Пакетів нема', T) > 0) and
    (Pos('носій не вставлено', T) > 0) and (Pos('Покоління', T) = 0), T);
  Check('діалог: показ пакетів не змінює дозвіл кроку «Далі»',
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
