{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест пакетів покоління у вікні інсталятора (#1654): звіт провайдера, нормалізація,
  текст, докази й справжній діалог кроку "Згода".

  Запуск: vy_install_pkgs_selftest --selftest }

program vy_install_pkgs_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_install_pkgs, vy_install_app, vy_install_dlg;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  Check('розмір: 0 байтів', PkgSizeText(0) = '0 Б', '');
  Check('розмір: 1 байт', PkgSizeText(1) = '1 Б', '');
  Check('розмір: 1023 байти', PkgSizeText(1023) = '1023 Б', '');
  Check('розмір: 1024 це 1 КіБ', PkgSizeText(1024) = '1 КіБ', '');
  Check('розмір: 1025 округлюється вгору', PkgSizeText(1025) = '2 КіБ', '');
  Check('розмір: 1 МіБ', PkgSizeText(1024 * 1024) = '1 МіБ', '');
  Check('розмір: 445483000 це 425 МіБ', PkgSizeText(445483000) = '425 МіБ', '');
  Check('розмір: 1 ГіБ', PkgSizeText(Int64(1024) * 1024 * 1024) = '1 ГіБ', '');
  Check('розмір: від''ємне не лишається від''ємним', PkgSizeText(-5) = '0 Б', '');
end;

procedure TestNormalize;
var
  R, C: TPkgReport;
begin
  C := Good;
  PkgSettle(C);
  Check('добрий звіт лишається доступним', C.Available and (C.Refusal = '') and (C.Count = 3), '');
  PkgClear(R);
  Check('порожній звіт це відмова з причиною', Refused(R), '');
  R := Good;
  R.Available := False;
  C := R;
  PkgSettle(C);
  Check('Available=False без причини отримує причину', C.Refusal <> '', '');
  R.Refusal := 'носій не вставлено';
  C := R;
  PkgSettle(C);
  Check('причина джерела зберігається', C.Refusal = 'носій не вставлено', '');
  Check('при відмові список очищено', C.Count = 0, '');
  R := Good; R.Generation := 0;
  Check('покоління 0 відхиляється', Refused(R), '');
  R := Good; R.Count := 0;
  Check('Available без пакетів відхиляється', Refused(R), '');
  R := Good; R.Count := PkgItemMax + 1;
  Check('кількість понад ліміт відхиляється', Refused(R), '');
  R := Good; R.Items[1].Id := '';
  Check('порожній ID відхиляється', Refused(R), '');
  R := Good; R.Items[1].Id := 'a b-1.0-1234567';
  Check('пробіл в ID відхиляється', Refused(R), '');
  R := Good; R.Items[1].Id := 'x' + #10 + 'yyyyyyyy';
  Check('керувальний символ в ID відхиляється', Refused(R), '');
  R := Good; R.Items[1].Id := 'ab';
  Check('закороткий ID відхиляється', Refused(R), '');
  R := Good; R.Items[1].Size := 0;
  Check('розмір 0 відхиляється', Refused(R), '');
  R := Good; R.Items[1].Size := Int64(5) * 1024 * 1024 * 1024;
  Check('розмір понад 4 ГіБ відхиляється', Refused(R), '');
  R := Good; R.Items[2].Id := R.Items[0].Id;
  Check('повторний ID відхиляється', Refused(R), '');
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
    (Pos(#10 + 'bazar-0.1.0-cf9ad0f  3 МіБ', S) > 0) and (Pos(#10 + 'fpc-3.3.1-a1739be  425 МіБ', S) > 0), '');
  Check('текст: порядок пакетів як у звіті', Pos('bazar', S) < Pos('fpc', S), '');
  R := Good;
  R.Items[0].Size := 0;
  Check('текст: недійсний звіт дає порожній текст', PkgSummaryText(R, 7) = '', '');
  PkgClear(R);
  Check('текст: порожній звіт дає порожній текст', PkgSummaryText(R, 7) = '', '');
  S := PkgSummaryText(Good, 1);
  Check('текст: обмеження рядків зводиться до "ще N"', Pos('...ще 2', S) > 0, S);
  S := PkgSummaryText(Good, 0);
  Check('текст: без рядків лише заголовок', (Pos(#10, S) = 0) and (S <> ''), '');
  R := Good;
  R.Count := PkgItemMax;
  for I := 0 to PkgItemMax - 1 do
  begin
    R.Items[I].Id := 'pkg' + IntToStr(1000 + I) + '-1.0-abcdef' + IntToStr(I mod 10);
    R.Items[I].Size := 1000;
  end;
  Check('текст: 256 пакетів проходять', Pos('пакетів 256', PkgSummaryText(R, 3)) > 0, '');
  R.Count := PkgItemMax + 1;
  Check('текст: 257 пакетів це відмова', Refused(R) and (PkgSummaryText(R, 3) = ''), '');
end;

procedure TestEvidence;
var
  Ev: TInstallerEvidence;
  R: TPkgReport;
begin
  InstallerEvidenceClear(Ev);
  Check('докази: за замовчуванням пакетів нема', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''), '');
  InstallerAppEvidenceFromPackages(nil, Ev);
  Check('докази: без джерела лишаються порожніми', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal = ''), '');
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check('докази: добрий звіт заповнює показ', Ev.PackagesAvailable and (Ev.PackagesRefusal = '') and
    (Pos('fpc-3.3.1-a1739be', Ev.PackagesSummary) > 0), '');
  R := Good;
  R.Items[0].Size := 0;
  GRep := R;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  Check('докази: недійсний звіт стає відмовою й очищає список', (not Ev.PackagesAvailable) and
    (Ev.PackagesSummary = '') and (Ev.PackagesRefusal <> ''), '');
end;

procedure TestWindowEvidence;
var
  Ev: TInstallerEvidence;
  Hw: THwSnapshot;
begin
  Hw := SyntheticVerified;
  InstallerAppSetPackageSource(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('вікно: без джерела докази без пакетів', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''), '');
  GRep := Good;
  InstallerAppSetPackageSource(@SrcGlobal);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('вікно: докази несуть пакети підключеного джерела', Ev.PackagesAvailable and
    (Pos('Покоління 33', Ev.PackagesSummary) = 1), '');
  Check('вікно: докази обладнання лишились', Ev.ReportPresent and (Ev.ReportId = Hw.ReportId), '');
  InstallerAppSetPackageSource(nil);
  InstallerAppEvidenceCurrent(Hw, Ev);
  Check('вікно: після відключення пакетів знову нема', (not Ev.PackagesAvailable) and (Ev.PackagesSummary = ''), '');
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
  Check('діалог: без джерела нічого про пакети', (Pos('Пакетів нема', Base) = 0) and (Pos('Покоління', Base) = 0), '');
  GRep := Good;
  InstallerAppEvidenceFromPackages(@SrcGlobal, Ev);
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('діалог: згода показує покоління', Pos('Покоління 33', T) > 0, T);
  Check('діалог: згода показує пакет fpc з розміром', Pos('fpc-3.3.1-a1739be  425 МіБ', T) > 0, T);
  Check('діалог: решта кроку не зникла', Pos('Згода (перегляд', T) > 0, '');
  InstallerEvidenceClear(Ev);
  InstallerAppEvidenceFromHw(Hw, Ev);
  Ev.PackagesRefusal := 'носій не вставлено';
  InstallerBuildStep(Dlg, isConsent, Hw, Ev, 0);
  T := DialogText(Dlg);
  Check('діалог: відмова показує причину замість списку', (Pos('Пакетів нема', T) > 0) and
    (Pos('носій не вставлено', T) > 0) and (Pos('Покоління', T) = 0), T);
  Check('діалог: показ пакетів не змінює дозвіл кроку "Далі"',
    InstallerStepAllowsNext(isConsent, Hw, Ev) = Allows, '');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
