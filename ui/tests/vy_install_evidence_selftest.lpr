{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Самотест InstallerEvidenceAllowsDownstream: чи можна рухатись дал╕.

  Це брама перед ус╕м, що йде п╕сля вибору диска. Кожна з п'яти умов
  мусить закривати ╖╖ ОКРЕМО: якщо одна перестане д╕яти, ╕нсталятор
  п╕де дал╕ без св╕жого зв╕ту або без зб╕гу проф╕лю - ╕ н╕хто не
  побачить, чому.

  Запуск: vy_install_evidence_selftest --selftest }

program vy_install_evidence_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D0#$CF#$D7#$CE#$C9#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$C4#$C1#$CC#$A6,
    InstallerEvidenceAllowsDownstream(E));
end;

procedure TestEachBlocks;
var
  E: TInstallerEvidence;
begin
  { По одному - щоб було видно, ЯКА умова перестала д╕яти. }
  FullEvidence(E); E.ReportPresent := False;
  Check(#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$2D' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1, not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ReportFresh := False;
  Check(#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$2D' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1, not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileSelected := False;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF' '#$2D' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1, not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileState := ipsUnmatched;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$2D' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1,
    not InstallerEvidenceAllowsDownstream(E));

  FullEvidence(E); E.ProfileMatchesReport := False;
  Check(#$DA#$D7#$A6#$D4' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$D5#$A4' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$2D' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1,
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
  Check(#$D6#$CF#$C4#$C5#$CE' '#$A6#$CE#$DB#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$C2#$D2#$C1#$CD#$D5, Ok);
end;

procedure TestRefresh;
var
  S: TInstallerState;
begin
  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  InstallerRefresh(S);
  Check(#$D0#$CF#$D7#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C5' '#$CF#$C2#$CD#$C5#$D6#$D5#$C0#$D4#$D8, not S.EvidenceRestricted);
  { Попередн╕й перегляд лиша╓ться ╓диним режимом: APPLY тут не живе. }
  Check(#$D2#$C5#$D6#$C9#$CD' '#$2D' '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4, S.PreviewOnly);

  FillChar(S, SizeOf(S), 0);
  FullEvidence(S.Evidence);
  S.Evidence.ReportFresh := False;
  InstallerRefresh(S);
  Check(#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$CF#$C2#$CD#$C5#$D6#$D5#$A4, S.EvidenceRestricted);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_evidence_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$C2#$D2#$C1#$CD#$C9' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7);
  TestAllows;
  TestEachBlocks;
  TestProfileStateMustBeValidated;
  TestRefresh;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6);
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(0);
end.
