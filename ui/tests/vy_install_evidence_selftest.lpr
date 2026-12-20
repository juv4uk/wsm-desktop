{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Самотест InstallerEvidenceAllowsDownstream: чи можна рухатись дал╕.

  Це брама перед ус╕м, що йде п╕сля вибору диска. Кожна з п'яти умов
  мусить закривати ╖╖ ОКРЕМО: якщо одна перестане д╕яти, ╕нсталятор
  п╕де дал╕ без св╕жого зв╕ту або без зб╕гу проф╕лю - ╕ н╕хто не
  побачить, чому.

  Запуск: vy_install_evidence_selftest --selftest }

program vy_install_evidence_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_install;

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
  Check('повний наб╕р доказ╕в дозволя╓ дал╕',
    InstallerEvidenceAllowsDownstream(E));
end;

procedure TestEachBlocks;
var
  E: TInstallerEvidence;
begin
  { По одному - щоб було видно, ЯКА умова перестала д╕яти. }
  FullEvidence(E); E.ReportPresent := False;
  Check('без зв╕ту - не можна', not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ReportFresh := False;
  Check('застар╕лий зв╕т - не можна', not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileSelected := False;
  Check('проф╕ль не обрано - не можна', not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileState := ipsUnmatched;
  Check('проф╕ль не зб╕га╓ться - не можна',
    not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileMatchesReport := False;
  Check('зв╕т не п╕дтверджу╓ проф╕ль - не можна',
    not InstallerEvidenceAllowsDownstream(E));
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
  { Лише ipsValidated в╕дкрива╓ браму. ipsAmbiguous - теж н╕: два
    проф╕л╕ п╕дходять, ╕ вибирати за людину не можна. }
  Ok := True;
  for I := 0 to High(Others) do
  begin
    FullEvidence(E);
    E.ProfileState := Others[I];
    if InstallerEvidenceAllowsDownstream(E) then
      Ok := False;
  end;
  Check('жоден ╕нший стан проф╕лю не в╕дкрива╓ браму', Ok);
end;

procedure TestRefresh;
var
  S: TInstallerState;
begin
  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  InstallerRefresh(S);
  Check('повн╕ докази не обмежують', not S.EvidenceRestricted);
  { Попередн╕й перегляд лиша╓ться ╓диним режимом: APPLY тут не живе. }
  Check('режим - лише перегляд', S.PreviewOnly);

  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  S.Evidence.ReportFresh := False;
  InstallerRefresh(S);
  Check('застар╕лий зв╕т обмежу╓', S.EvidenceRestricted);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_evidence_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: самотест брами доказ╕в');
  TestAllows;
  TestEachBlocks;
  TestProfileStateMustBeValidated;
  TestRefresh;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
