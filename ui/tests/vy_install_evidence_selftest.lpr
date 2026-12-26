{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест InstallerEvidenceAllowsDownstream: чи можна рухатись далі.

  Це брама перед усім, що йде після вибору диска. Кожна з п'яти умов
  мусить закривати її ОКРЕМО: якщо одна перестане діяти, інсталятор
  піде далі без свіжого звіту або без збігу профілю - і ніхто не
  побачить, чому.

  Запуск: vy_install_evidence_selftest --selftest }

program vy_install_evidence_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_install;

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

procedure FullEvidence(out E: TInstallerEvidence);
begin
  FillChar(E, SizeOf(E), 0);
  E.ReportPresent := True;
  E.ReportFresh := True;
  E.ProfileSelected := True;
  E.ProfileState := ipsValidated;
  E.ProfileMatchesReport := True;
end;

procedure TestAllows;
var
  E: TInstallerEvidence;
begin
  FullEvidence(E);
  Check('повний набір доказів дозволяє далі',
    InstallerEvidenceAllowsDownstream(E), '');
end;

procedure TestEachBlocks;
var
  E: TInstallerEvidence;
begin
  { По одному - щоб було видно, ЯКА умова перестала діяти. }
  FullEvidence(E); E.ReportPresent := False;
  Check('без звіту - не можна', not InstallerEvidenceAllowsDownstream(E), '');

  FullEvidence(E); E.ReportFresh := False;
  Check('застарілий звіт - не можна', not InstallerEvidenceAllowsDownstream(E), '');

  FullEvidence(E); E.ProfileSelected := False;
  Check('профіль не обрано - не можна', not InstallerEvidenceAllowsDownstream(E), '');

  FullEvidence(E); E.ProfileState := ipsUnmatched;
  Check('профіль не збігається - не можна',
    not InstallerEvidenceAllowsDownstream(E), '');

  FullEvidence(E); E.ProfileMatchesReport := False;
  Check('звіт не підтверджує профіль - не можна',
    not InstallerEvidenceAllowsDownstream(E), '');
end;

procedure TestProfileStateMustBeValidated;
const
  Others: array[0..4] of TInstallerProfileState = (
    ipsNoProfile, ipsEvidenceMissing, ipsEvidenceInvalid,
    ipsUnmatched, ipsAmbiguous);
var
  E: TInstallerEvidence;
  I: LongInt;
  Ok: Boolean;
begin
  { Лише ipsValidated відкриває браму. ipsAmbiguous - теж ні: два
    профілі підходять, і вибирати за людину не можна. }
  Ok := True;
  for I := 0 to High(Others) do
  begin
    FullEvidence(E);
    E.ProfileState := Others[I];
    if InstallerEvidenceAllowsDownstream(E) then
      Ok := False;
  end;
  Check('жоден інший стан профілю не відкриває браму', Ok, '');
end;

procedure TestRefresh;
var
  S: TInstallerState;
begin
  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  InstallerRefresh(S);
  Check('повні докази не обмежують', not S.EvidenceRestricted, '');
  { Попередній перегляд лишається єдиним режимом: APPLY тут не живе. }
  Check('режим - лише перегляд', S.PreviewOnly, '');

  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  S.Evidence.ReportFresh := False;
  InstallerRefresh(S);
  Check('застарілий звіт обмежує', S.EvidenceRestricted, '');
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_evidence_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: самотест брами доказів');
  TestAllows;
  TestEachBlocks;
  TestProfileStateMustBeValidated;
  TestRefresh;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
