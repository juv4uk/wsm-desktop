{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Побудова крок╕в ╕нсталятора через наявний системний TDialog.

  Модуль заповню╓ TDialog засобами vy_ctrl. Самост╕йного в╕кна,
  малювання, циклу под╕й, читання файл╕в ╕ запуску команд тут нема╓.
  Власник в╕кна - система "Вишня"; вона в╕дкрива╓ д╕алог через WmAddDialog.

  Довг╕ списки диск╕в обмежен╕ стор╕нками по 14 рядк╕в; сам список н╕коли
  не перевищу╓ системний л╕м╕т 16 рядк╕в по 47 байт.
}
{$mode objfpc}{$H+}
unit vy_install_dlg;

interface

uses
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_text, vy_wm;

const
  InstCmdBack       = CmdAppBase + 24;
  InstCmdNext       = CmdAppBase + 25;
  InstCmdCancel     = CmdAppBase + 26;
  InstCmdPreview    = CmdAppBase + 27;
  InstCmdJournal    = CmdAppBase + 28;
  InstCmdDiskPrev   = CmdAppBase + 32;
  InstCmdDiskNext   = CmdAppBase + 33;
  InstPageRows      = 14;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt = 0): LongInt;

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
function InstallerDialogSelectedDiskIndex(const Dlg: TDialog;
  DiskPage: LongInt): LongInt;

function InstallerDialogSelfTest(out Failures: string): Boolean;

implementation

const
  TextMaxW = 360;      { видима ширина д╕алогу 380 без пол╕в }

function ShortText(const S: string; MaxBytes: LongInt): string;
var
  N: LongInt;
begin
  N := Length(S);
  if N > MaxBytes then
    N := MaxBytes;
  while (N > 0) and (N < Length(S)) and
        ((Ord(S[N + 1]) and $C0) = $80) do
    Dec(N);
  Result := Copy(S, 1, N);
end;

{ П╕дпис не втрача╓ сл╕в: елемент трима╓ лише 63 байти (близько 30 л╕тер), тож довший текст
  переноситься на другий рядок (на 10 п╕ксел╕в нижче) по останньому проб╕лу, а те, що не вм╕стилося
  й там, скорочу╓ться з "...". Ран╕ше довге пов╕домлення р╕залося мовчки, нав╕ть посеред л╕тери. }
procedure Lbl(var Dlg: TDialog; X, Y: LongInt; const S: string);
const
  Per = 62;
var
  K: LongInt;
  A, B: string;
begin
  if Length(S) <= Per then
  begin
    DlgLabel(Dlg, X, Y, FitText(S, TextMaxW + 4 - X));
    Exit;
  end;
  K := Per;
  while (K > 1) and (S[K] <> ' ') do
    Dec(K);
  if K <= 1 then
  begin
    K := Per;
    while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
      Dec(K);
  end;
  A := Copy(S, 1, K);
  B := Trim(Copy(S, K + 1, Length(S)));
  DlgLabel(Dlg, X, Y, FitText(A, TextMaxW + 4 - X));
  if Length(B) > Per then
    B := FitText(ShortText(B, Per - 3), TextMaxW + 4 - X) + '...';
  if B <> '' then
    DlgLabel(Dlg, X, Y + 10, FitText(B, TextMaxW + 4 - X));
end;

function InstallerReportEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Це зв╕рення provenance, не повторна вал╕дац╕я report.
    Backend result ма╓ стосуватися того самого report ╕ schema, що й snapshot. }
  Result :=
    (Trim(Hw.ReportId) <> '') and
    (Trim(Ev.ReportId) <> '') and
    (Ev.ReportPresent = (Hw.Report <> hrsMissing)) and
    (Ev.ReportFresh = (Hw.Report = hrsFresh)) and
    (Ev.ReportId = Hw.ReportId) and
    (Ev.ReportSchemaVersion = Hw.SchemaVersion);
end;

function InstallerProfileEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Уникнути застосування вал╕дованого evidence ╕ншого проф╕лю. }
  Result :=
    (Ev.ProfileSelected = (Trim(Hw.ProfileSlug) <> '')) and
    (Ev.ProfileSlug = Hw.ProfileSlug) and
    (Ev.ProfileMatchesReport = Hw.ProfileMatchesReport);
end;

function InstallerSelectedDiskBlockReason(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
var
  Index: LongInt;
begin
  if not InstallerReportEvidenceMatches(Hw, Ev) then
    Exit(#$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$DA#$D7#$A6#$D4#$D5' '#$C1#$C2#$CF' '#$D7#$C5#$D2#$D3#$A6#$A7' '#$D3#$C8#$C5#$CD#$C9'.');
  if not InstallerProfileEvidenceMatches(Hw, Ev) then
    Exit(#$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$CF#$CD#$D5' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'.');
  Index := Hw.SelectedDiskIndex;
  if Index < 0 then
    Exit(#$E3#$A6#$CC#$D8#$CF#$D7#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'.');
  if Index > High(Hw.Disks) then
    Exit(#$B6#$CE#$C4#$C5#$CB#$D3' '#$C3#$A6#$CC#$D8#$CF#$D7#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$DA#$CE#$A6#$CD#$CB#$C1' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'.');
  if not Hw.Disks[Index].IdentityEvaluated then
    Exit(#$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'.');
  if Hw.Disks[Index].Removable then
    Exit(#$FA#$CE#$A6#$CD#$CE#$C9#$CA' '#$CE#$CF#$D3#$A6#$CA' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$C2#$D5#$D4#$C9' '#$C3#$A6#$CC#$D8#$CF#$D7#$C9#$CD' '#$C4#$C9#$D3#$CB#$CF#$CD'.');
  if not Hw.Disks[Index].IdentityMatched then
    Exit(#$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C5#$CD'.');
  if not Ev.TargetIdentityCaptured then
    Exit(#$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$DD#$C5' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$C9#$CC#$C1' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1'.');
  if Ev.SelectedDiskIndex <> Hw.SelectedDiskIndex then
    Exit(#$E4#$CF#$CB#$C1#$DA' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$CF#$D3#$D4#$A6' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$C4#$C9#$D3#$CB#$D5'.');
  Result := '';
end;

function InstallerSelectedDiskEvidenceReady(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  Result := InstallerReportEvidenceMatches(Hw, Ev)
    and InstallerProfileEvidenceMatches(Hw, Ev)
    and InstallerEvidenceAllowsDownstream(Ev)
    and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport
    and HwSelectedDiskAvailable(Hw)
    and Ev.TargetIdentityCaptured
    and (Ev.SelectedDiskIndex = Hw.SelectedDiskIndex);
end;

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
var
  TargetReady: Boolean;
begin
  TargetReady := InstallerSelectedDiskEvidenceReady(Hw, Ev);
  case Step of
    isHardware:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and HwAllowsProfile(Hw) and Ev.ReportPresent and Ev.ReportFresh;
    isProfile:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport;
    isTarget:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev) and TargetReady;
    isPartition:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '');
    isConsent:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '')
        and (Trim(Ev.ConsentStepPurpose) <> '')
        and (Trim(Ev.ConsentStepDigest) <> '');
    isSummary:
      Result := False;
  else
    Result := False;
  end;
end;

function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
begin
  Result := '';
  if InstallerStepAllowsNext(Step, Hw, Ev) then
    Exit;

  case Step of
    isHardware:
      begin
        if Hw.Report = hrsMissing then
          Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'.'
        else if Hw.Report <> hrsFresh then
          Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$D7' '#$C1#$C2#$CF' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5'.'
        else if Trim(Hw.ReportId) = '' then
          Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$CE#$C5' '#$CD#$C1#$A4' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1'.'
        else if Trim(Ev.ReportId) = '' then
          Result := #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CC#$C1' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$D7#$A6#$D4#$D5'.'
        else if Ev.ReportId <> Hw.ReportId then
          Result := #$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$DA#$D7#$A6#$D4#$D5'.'
        else if Ev.ReportSchemaVersion <> Hw.SchemaVersion then
          Result := #$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$A6#$CA' '#$D7#$C5#$D2#$D3#$A6#$A7' '#$D3#$C8#$C5#$CD#$C9' '#$DA#$D7#$A6#$D4#$D5'.'
        else if not InstallerReportEvidenceMatches(Hw, Ev) then
          Result := #$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$D5#$C0#$D4#$D8' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$D7#$A6#$D4'.'
        else
        begin
          Result := HwBlockReason(Hw);
          if Result = '' then
            Result := #$FA#$D7#$A6#$D4' '#$D0#$D2#$CF' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'.';
        end;
      end;
    isProfile:
      begin
        if not InstallerReportEvidenceMatches(Hw, Ev) then
          Result := #$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$DA#$D7#$A6#$D4#$D5' '#$C1#$C2#$CF' '#$D7#$C5#$D2#$D3#$A6#$A7' '#$D3#$C8#$C5#$CD#$C9'.'
        else if not InstallerProfileEvidenceMatches(Hw, Ev) then
          Result := #$F0#$C5#$D2#$C5#$C4#$C1#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$CE#$C1#$CC#$C5#$D6#$C1#$D4#$D8' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$CF#$CD#$D5' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'.'
        else if not Ev.ProfileSelected then
          Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF' - '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF' '#$C4#$CC#$D1' '#$C3#$D8#$CF#$C7#$CF' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'.'
        else if Ev.ProfileState <> ipsValidated then
          Result := InstallerProfileStateText(Ev.ProfileState)
        else if not Ev.ProfileMatchesReport then
          Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CD' '#$DA#$D7#$A6#$D4#$CF#$CD'.'
        else
          Result := #$EE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C9#$C8' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'.';
      end;
    isTarget:
      begin
        if not InstallerEvidenceAllowsDownstream(Ev) then
          Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$A6' '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1'.'
        else
          Result := InstallerSelectedDiskBlockReason(Hw, Ev);
      end;
    isPartition:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          Result := InstallerSelectedDiskBlockReason(Hw, Ev)
        else
          Result := #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$C9#$CA' '#$D0#$CC#$C1#$CE' '#$D2#$CF#$DA#$CD#$A6#$D4#$CB#$C9' '#$DD#$C5' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'.';
      end;
    isConsent:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          Result := InstallerSelectedDiskBlockReason(Hw, Ev)
        else if Trim(Ev.PlanDigest) = '' then
          Result := #$EE#$C5#$CD#$C1#$A4' '#$D7#$A6#$C4#$C2#$C9#$D4#$CB#$C1' '#$D0#$CC#$C1#$CE#$D5'.'
        else if Trim(Ev.ConsentStepPurpose) = '' then
          Result := #$EE#$C5#$CD#$C1#$A4' '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'.'
        else if Trim(Ev.ConsentStepDigest) = '' then
          Result := #$EE#$C5#$CD#$C1#$A4' '#$D7#$A6#$C4#$C2#$C9#$D4#$CB#$C1' '#$CB#$CF#$CE#$CB#$D2#$C5#$D4#$CE#$CF#$C7#$CF' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'.'
        else
          Result := #$F0#$C5#$D2#$C5#$C4#$D5#$CD#$CF#$D7#$C9' '#$CF#$C7#$CC#$D1#$C4#$D5' '#$DA#$C7#$CF#$C4#$C9' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'.';
      end;
    isSummary:
      Result := #$E3#$C5' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$CB#$D2#$CF#$CB'.';
  end;
end;

function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
begin
  case Command of
    icBack:
      if Step = isHardware then
        Result := #$E3#$C5' '#$D0#$C5#$D2#$DB#$C9#$CA' '#$CB#$D2#$CF#$CB'.'
      else
        Result := '';
    icNext:
      Result := InstallerNextBlockReason(Step, Hw, Ev);
    icCancel:
      if Step = isSummary then
        Result := #$F3#$C5#$C1#$CE#$D3' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4#$D5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF'.'
      else
        Result := '';
    icPreview:
      if not Ev.ReportPresent then
        Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4#$D5' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'.'
      else
        Result := '';
    icJournal:
      if not Ev.JournalAvailable then
        Result := #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$CE#$C1#$C4#$C1#$CC#$C1' '#$D6#$D5#$D2#$CE#$C1#$CC' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'.'
      else
        Result := '';
  else
    Result := #$EB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$CE#$C1' '#$C3#$D8#$CF#$CD#$D5' '#$CB#$D2#$CF#$C3#$A6'.';
  end;
end;

function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
begin
  if Length(Hw.Disks) = 0 then
    Exit(0);
  Result := (Length(Hw.Disks) + InstPageRows - 1) div InstPageRows;
end;

function InstallerDialogSelectedDiskIndex(const Dlg: TDialog;
  DiskPage: LongInt): LongInt;
var
  I, RowIndex: LongInt;
begin
  Result := -1;
  { Selection belongs to the list control, not to current keyboard focus.
    The host may inspect it after the user has moved focus to Next. }
  for I := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[I].Kind = ckList then
    begin
      RowIndex := DlgListSel(Dlg, I);
      if (RowIndex >= 0) and (RowIndex < InstPageRows) then
        Result := DiskPage * InstPageRows + RowIndex;
      Exit;
    end;
end;

procedure AddDiskList(var Dlg: TDialog; const Hw: THwSnapshot;
  DiskPage: LongInt; Y: LongInt);
var
  ListIndex, First, Last, I, PageCount: LongInt;
  Item: string;
begin
  PageCount := InstallerDiskPageCount(Hw);
  if PageCount = 0 then
  begin
    Lbl(Dlg, 4, Y, #$E4#$C9#$D3#$CB#$C9': '#$C4#$C1#$CE#$C9#$C8' '#$CE#$C5#$CD#$C1#$A4' - '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'.');
    Exit;
  end;

  if DiskPage < 0 then DiskPage := 0;
  if DiskPage >= PageCount then DiskPage := PageCount - 1;
  First := DiskPage * InstPageRows;
  Last := First + InstPageRows - 1;
  if Last >= Length(Hw.Disks) then
    Last := High(Hw.Disks);
  if Last - First + 1 > ListMax then
    Last := First + ListMax - 1;

  ListIndex := DlgList(Dlg, 4, Y, 350, 112);
  if ListIndex >= 0 then
    Dlg.Ctl[ListIndex].Sel := -1; { Нема╓ початково╖ ц╕л╕ без д╕╖ людини. }
  for I := First to Last do
  begin
    { Рядок списку обмежений 47 байтами (кирилиця 2 байти): без "/dev/" ╕ з короткими словами,
      щоб стан ╕дентичност╕ не обр╕зався. }
    Item := Hw.Disks[I].Name;
    if Copy(Item, 1, 5) = '/dev/' then
      Item := Copy(Item, 6, Length(Item));
    Item := Item + ' ' + Hw.Disks[I].Model;
    if Hw.Disks[I].Removable then
      Item := Item + ' '#$DA#$CE#$A6#$CD#$CE#$C9#$CA'';
    if not Hw.Disks[I].IdentityEvaluated then
      Item := Item + ' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''
    else if Hw.Disks[I].IdentityMatched then
      Item := Item + ' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1''
    else
      Item := Item + ' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
    if I = Hw.SelectedDiskIndex then
      Item := 'v ' + Item;
    DlgListAdd(Dlg, ListIndex, ShortText(Item, 47));
  end;

  if (Hw.SelectedDiskIndex >= First) and (Hw.SelectedDiskIndex <= Last) then
    Dlg.Ctl[ListIndex].Sel := Hw.SelectedDiskIndex - First;
  Lbl(Dlg, 240, Y + 116, Format(#$F3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' %d '#$A6#$DA' %d',
    [DiskPage + 1, PageCount]));
  if DiskPage > 0 then
    DlgButton(Dlg, 4, Y + 130, 72, #$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6'', InstCmdDiskPrev, False);
  if DiskPage + 1 < PageCount then
    DlgButton(Dlg, 82, Y + 130, 72, #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$A6'', InstCmdDiskNext, False);
end;

procedure AddActionButtons(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence);
var
  CancelIndex, BackIndex: LongInt;
  BlockReason: string;
begin
  CancelIndex := -1;
  BackIndex := -1;
  if Step <> isHardware then
    BackIndex := DlgButton(Dlg, 4, 236, 48, InstallerCommandLabel(icBack),
      InstCmdBack, False);

  if Step <> isSummary then
  begin
    if InstallerStepAllowsNext(Step, Hw, Ev) then
      DlgButton(Dlg, 56, 236, 48, InstallerCommandLabel(icNext),
        InstCmdNext, False)
    else
    begin
      BlockReason := InstallerNextBlockReason(Step, Hw, Ev);
      if (Step = isHardware) or (Step = isTarget) then
        Lbl(Dlg, 4, 210, ShortText(#$E4#$C1#$CC#$A6' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF': ' + BlockReason, 110))
      else
        Lbl(Dlg, 4, 188, ShortText(#$E4#$C1#$CC#$A6' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF': ' + BlockReason, 110));
    end;
  end;

  { Попередн╕й перегляд ╕ журнал - окрем╕ read-only команди. }
  if Ev.ReportPresent then
    DlgButton(Dlg, 108, 236, 78, #$F0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'', InstCmdPreview, False);
  if Ev.JournalAvailable then
    DlgButton(Dlg, 190, 236, 78, #$F6#$D5#$D2#$CE#$C1#$CC'', InstCmdJournal, False);

  if Step <> isSummary then
  begin
    CancelIndex := DlgButton(Dlg, 300, 236, 72,
      InstallerCommandLabel(icCancel), InstCmdCancel, False);
    Dlg.CancelCmd := InstCmdCancel;
    if CancelIndex >= 0 then
      Dlg.Focus := CancelIndex;
  end
  else
  begin
    { П╕дсумок не ма╓ команди "Скасувати": Esc поверта╓ до перегляду згоди. }
    Dlg.CancelCmd := InstCmdBack;
    if BackIndex >= 0 then
      Dlg.Focus := BackIndex;
  end;
end;

function BuildHardware(var Dlg: TDialog; const Hw: THwSnapshot;
  DiskPage: LongInt): LongInt;
begin
  Lbl(Dlg, 4, 4, #$EF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'');
  if Trim(Hw.CpuModel) = '' then
    Lbl(Dlg, 4, 15, #$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'')
  else
    Lbl(Dlg, 4, 15, ShortText(#$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2': ' + Hw.CpuModel, 100));
  if Hw.MemoryMiB <= 0 then
    Lbl(Dlg, 4, 26, #$F0#$C1#$CD''''#$D1#$D4#$D8': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'')
  else
    Lbl(Dlg, 4, 26, Format(#$F0#$C1#$CD''''#$D1#$D4#$D8': %d '#$ED#$A6#$E2'', [Hw.MemoryMiB]));
  if Trim(Hw.Firmware) = '' then
    Lbl(Dlg, 4, 37, #$F0#$D2#$CF#$DB#$C9#$D7#$CB#$C1': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'')
  else
    Lbl(Dlg, 4, 37, ShortText(#$F0#$D2#$CF#$DB#$C9#$D7#$CB#$C1': ' + Hw.Firmware, 100));
  case Hw.Report of
    hrsFresh:
      Lbl(Dlg, 4, 48, ShortText(#$FA#$D7#$A6#$D4' wsm-hwcheck: '#$D3#$D7#$A6#$D6#$C9#$CA'; ' + Hw.ReportId, 100));
    hrsStale:
      Lbl(Dlg, 4, 48, #$FA#$D7#$A6#$D4' wsm-hwcheck: '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA'');
    hrsMissing:
      Lbl(Dlg, 4, 48, #$FA#$D7#$A6#$D4' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'');
  end;
  if (Trim(Hw.SchemaVersion) = '') and (Trim(Hw.ReportSource) = '') then
    Lbl(Dlg, 4, 59, #$F3#$C8#$C5#$CD#$C1' '#$D4#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'')
  else if Trim(Hw.SchemaVersion) = '' then
    Lbl(Dlg, 4, 59, ShortText(#$E4#$D6#$C5#$D2#$C5#$CC#$CF': ' + Hw.ReportSource, 100))
  else
    Lbl(Dlg, 4, 59, ShortText(#$F3#$C8#$C5#$CD#$C1': ' + Hw.SchemaVersion +
      '; '#$C4#$D6#$C5#$D2#$C5#$CC#$CF': ' + Hw.ReportSource, 100));
  AddDiskList(Dlg, Hw, DiskPage, 76);
  Result := Dlg.Count;
end;

function BuildProfile(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, #$F0#$D2#$CF#$C6#$A6#$CC#$D8'');
  Lbl(Dlg, 4, 18, #$F3#$D4#$C1#$CE': ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 32, ShortText(#$F0#$D2#$CF#$C6#$A6#$CC#$D8': ' + Ev.ProfileSlug, 100));
  Lbl(Dlg, 4, 46, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7': ' + Ev.ProfileSourceDigest, 100));
  Lbl(Dlg, 4, 60, ShortText(#$FA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1': ' + Ev.ProfileMatchDetails, 100));
  if Length(Hw.KnownLimitations) > 0 then
    Lbl(Dlg, 4, 76, ShortText(#$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1': ' + Hw.KnownLimitations[0], 100));
  if Length(Hw.NotAssessed) > 0 then
    Lbl(Dlg, 4, 90, ShortText(#$EE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF': ' + Hw.NotAssessed[0], 100));
  if Hw.ProfileEvidenceSource <> '' then
    Lbl(Dlg, 4, 212, ShortText(#$E4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7': ' + Hw.ProfileEvidenceSource, 110))
  else
    Lbl(Dlg, 4, 212, #$E4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7': '#$DA#$D7#$A6#$D4' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8'.');
  Result := Dlg.Count;
end;

function BuildTarget(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence; DiskPage: LongInt): LongInt;
begin
  Lbl(Dlg, 4, 4, #$E3#$A6#$CC#$D8' ('#$C4#$C9#$D3#$CB') - '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'');
  Lbl(Dlg, 4, 18, Format(#$F0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$C8' '#$CE#$C5#$DA#$CE#$A6#$CD#$CE#$C9#$C8' '#$C4#$C9#$D3#$CB#$A6#$D7': %d',
    [HwUsableDiskCount(Hw)]));
  if HwSelectedDiskAvailable(Hw) then
  begin
    Lbl(Dlg, 4, 32, ShortText(#$EF#$C2#$D2#$C1#$CE#$CF': ' +
      Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model, 100));
    if InstallerSelectedDiskEvidenceReady(Hw, Ev) then
      Lbl(Dlg, 4, 46, #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'')
    else if Ev.TargetIdentityCaptured then
      Lbl(Dlg, 4, 46, ShortText(
        InstallerSelectedDiskBlockReason(Hw, Ev), 100))
    else
      Lbl(Dlg, 4, 46, #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'');
  end
  else if Hw.SelectedDiskIndex < 0 then
    Lbl(Dlg, 4, 32, #$E3#$A6#$CC#$D8#$CF#$D7#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$DD#$C5' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'')
  else
    Lbl(Dlg, 4, 32, #$E3#$A6#$CC#$D8#$CF#$D7#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF#$A7' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$CF#$D3#$D4#$A6'');
  Lbl(Dlg, 4, 60, #$E4#$D6#$C5#$D2#$C5#$CC#$CF': '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1'.');
  AddDiskList(Dlg, Hw, DiskPage, 78);
  Result := Dlg.Count;
end;

function SelectedDiskSummary(const Hw: THwSnapshot): string;
begin
  if HwSelectedDiskAvailable(Hw) then
    Result := #$E3#$A6#$CC#$D8': ' + Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model
  else if Hw.SelectedDiskIndex < 0 then
    Result := #$E3#$A6#$CC#$D8': '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF''
  else
    Result := #$E3#$A6#$CC#$D8': '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'';
end;

function BuildPartition(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
var
  Y, P: LongInt;
  Rest: string;
begin
  Lbl(Dlg, 4, 4, #$F2#$CF#$DA#$CD#$A6#$D4#$CB#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4')');
  Lbl(Dlg, 4, 18, #$F0#$CC#$C1#$CE': ' + BoolToStr(Ev.PlanPreviewAvailable, #$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'', #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA''));
  Lbl(Dlg, 4, 32, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5': ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 46, Format(#$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1': %d; '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF': %d',
    [Ev.KnownLimitationsCount, Ev.NotAssessedCount]));
  Lbl(Dlg, 4, 62, ShortText(SelectedDiskSummary(Hw), 100));
  Y := 80;
  Rest := Ev.PlanSummary;
  while (Rest <> '') and (Y < 190) do
  begin
    P := Pos(#10, Rest);
    if P = 0 then
      P := Length(Rest) + 1;
    Lbl(Dlg, 4, Y, ShortText(Copy(Rest, 1, P - 1), 100));
    Rest := Copy(Rest, P + 1, Length(Rest));
    Inc(Y, 14);
  end;
  if (Ev.PlanRefusal <> '') and not Ev.PlanPreviewAvailable then
  begin
    Lbl(Dlg, 4, 80, #$F0#$CC#$C1#$CE#$D5' '#$CE#$C5#$CD#$C1':');
    Lbl(Dlg, 4, 94, ShortText(Ev.PlanRefusal, 100));
  end;
  Lbl(Dlg, 4, 212, #$E4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$CF#$CB#$C1#$DA#$D5': '#$D0#$CC#$C1#$CE' '#$D2#$CF#$DA#$CD#$A6#$D4#$CB#$C9'.');
  Result := Dlg.Count;
end;

{ Пакети покол╕ння п╕д згодою: що саме буде встановлено, або чому списку нема. Н╕чого не показу╓мо,
  коли джерело пакет╕в не п╕дключено (Ev без пол╕в пакет╕в): стар╕ кадри лишаються без зм╕н. }
procedure AddPackageLines(var Dlg: TDialog; const Ev: TInstallerEvidence; Y0: LongInt);
var
  Y, P: LongInt;
  Rest: string;
begin
  if Ev.PackagesAvailable and (Ev.PackagesSummary <> '') then
  begin
    Y := Y0;
    Rest := Ev.PackagesSummary;
    while (Rest <> '') and (Y < 200) do
    begin
      P := Pos(#10, Rest);
      if P = 0 then
        P := Length(Rest) + 1;
      Lbl(Dlg, 4, Y, ShortText(Copy(Rest, 1, P - 1), 60));
      Rest := Copy(Rest, P + 1, Length(Rest));
      Inc(Y, 12);
    end;
  end
  else if Ev.PackagesRefusal <> '' then
  begin
    Lbl(Dlg, 4, Y0, #$F0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1':');
    Lbl(Dlg, 4, Y0 + 12, ShortText(Ev.PackagesRefusal, 100));
  end;
end;

function BuildConsent(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, #$FA#$C7#$CF#$C4#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'; '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1')');
  Lbl(Dlg, 4, 18, Format(#$EB#$D2#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9': %d', [Ev.ConsentStepIndex]));
  Lbl(Dlg, 4, 32, ShortText(#$F0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1': ' + Ev.ConsentStepPurpose, 110));
  Lbl(Dlg, 4, 46, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5': ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CB#$D2#$CF#$CB#$D5': ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 76, ShortText(SelectedDiskSummary(Hw), 100));
  AddPackageLines(Dlg, Ev, 92);
  Lbl(Dlg, 4, 212, #$E4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$CF#$CB#$C1#$DA#$D5': '#$DA#$C7#$CF#$C4#$C1'; FPC '#$A7#$A7' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4'.');
  Result := Dlg.Count;
end;

function BuildSummary(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, #$F0#$A6#$C4#$D3#$D5#$CD#$CF#$CB'');
  Lbl(Dlg, 4, 18, ShortText(#$FA#$D7#$A6#$D4': ' + Ev.ReportId, 110));
  Lbl(Dlg, 4, 32, #$F0#$D2#$CF#$C6#$A6#$CC#$D8': ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 46, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5': ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText(#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9': ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 74, Format(#$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF': %d; '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1': %d; '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF': %d',
    [Ev.ConfirmedCount, Ev.KnownLimitationsCount, Ev.NotAssessedCount]));
  Lbl(Dlg, 4, 96, ShortText(SelectedDiskSummary(Hw), 100));
  Lbl(Dlg, 4, 112, #$FA#$C1#$D0#$C9#$D3' '#$CE#$C1' '#$C6#$A6#$DA#$C9#$DE#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'.');
  Lbl(Dlg, 4, 212, #$E4#$D6#$C5#$D2#$C5#$CC#$C1': '#$DA#$D7#$A6#$D4', '#$C4#$CF#$CB#$C1#$DA#$C9', '#$D0#$CC#$C1#$CE', '#$DA#$C7#$CF#$C4#$C1'.');
  Result := Dlg.Count;
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt): LongInt;
begin
  DlgInit(Dlg);
  case Step of
    isHardware:  Result := BuildHardware(Dlg, Hw, DiskPage);
    isProfile:   Result := BuildProfile(Dlg, Hw, Ev);
    isTarget:    Result := BuildTarget(Dlg, Hw, Ev, DiskPage);
    isPartition: Result := BuildPartition(Dlg, Hw, Ev);
    isConsent:   Result := BuildConsent(Dlg, Hw, Ev);
    isSummary:   Result := BuildSummary(Dlg, Hw, Ev);
  else
    Result := 0;
  end;
  AddActionButtons(Dlg, Step, Hw, Ev);
  Result := Dlg.Count;
end;

procedure DialogFailure(var Failures: string; const S: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + S;
end;

procedure DialogExpect(Condition: Boolean; var Failures: string;
  const S: string);
begin
  if not Condition then
    DialogFailure(Failures, S);
end;

function DialogHasDisabledReason(const Dlg: TDialog): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to Dlg.Count - 1 do
    if (Dlg.Ctl[I].Kind = ckLabel) and
       ((Dlg.Ctl[I].Y = 188) or (Dlg.Ctl[I].Y = 210) or
        (Dlg.Ctl[I].Y = 220)) and
       (Trim(Dlg.Ctl[I].Text) <> '') then
      Exit(True);
end;

function DialogContains(const Dlg: TDialog; const Needle: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to Dlg.Count - 1 do
    if Pos(Needle, Dlg.Ctl[I].Text) > 0 then
      Exit(True);
end;

procedure EvidenceForSnapshot(const Hw: THwSnapshot;
  var Ev: TInstallerEvidence);
begin
  InstallerEvidenceClear(Ev);
  Ev.ReportPresent := Hw.Report <> hrsMissing;
  Ev.ReportFresh := Hw.Report = hrsFresh;
  Ev.ReportId := Hw.ReportId;
  Ev.ReportSchemaVersion := Hw.SchemaVersion;
  Ev.ProfileSelected := Hw.ProfileSlug <> '';
  Ev.ProfileSlug := Hw.ProfileSlug;
  Ev.ProfileState := ipsNoProfile;
  if Ev.ProfileSelected then
  begin
    if not Hw.ProfileHasEvidence then
      Ev.ProfileState := ipsEvidenceMissing
    else if not Hw.ProfileMatchesReport then
      Ev.ProfileState := ipsUnmatched
    else
      Ev.ProfileState := ipsValidated;
  end;
  Ev.ProfileMatchesReport := Hw.ProfileMatchesReport;
  Ev.SelectedDiskIndex := Hw.SelectedDiskIndex;
  Ev.TargetIdentityCaptured := HwSelectedDiskAvailable(Hw);
  Ev.PlanPreviewAvailable := Hw.ProfileHasEvidence and Hw.ProfileMatchesReport
    and HwSelectedDiskAvailable(Hw);
  Ev.PlanDigest := 'synthetic-plan-digest';
  Ev.ConsentStepIndex := 1;
  Ev.ConsentStepPurpose := 'synthetic consent preview';
  Ev.ConsentStepDigest := 'synthetic-consent-digest';
end;

function InstallerDialogSelfTest(out Failures: string): Boolean;
var
  Machines: array[0..3] of THwSnapshot;
  Names: array[0..3] of string;
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Dlg: TDialog;
  Step: TInstallerStep;
  MachineIndex: LongInt;
  Provider: TStaticHwProvider;
  Snapshot: THwSnapshot;
  Pages: LongInt;
begin
  Failures := '';
  Machines[0] := SyntheticVerified;
  Machines[1] := SyntheticNoProfile;
  Machines[2] := SyntheticNoReport;
  Machines[3] := SyntheticIdentityMismatch;
  Names[0] := #$DA#$D7#$A6#$D4' '#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8'';
  Names[1] := #$DA#$D7#$A6#$D4' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'';
  Names[2] := #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5'';
  Names[3] := #$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';

  DialogExpect((Machines[2].CpuModel = '') and
    (Machines[2].MemoryMiB = 0) and (Machines[2].Firmware = '') and
    (Length(Machines[2].Disks) = 0),
    Failures, #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D6#$CF#$C4#$CE#$C1' '#$C8#$C1#$D2#$C1#$CB#$D4#$C5#$D2#$C9#$D3#$D4#$C9#$CB#$C1' '#$D7#$A6#$C4#$CF#$CD#$CF#$A7' '#$CD#$C1#$DB#$C9#$CE#$C9' '#$CE#$C5' '#$D5#$D3#$D0#$C1#$C4#$CB#$CF#$D7#$D5#$A4#$D4#$D8#$D3#$D1'');

  { В╕дсутн╕й report не може успадкувати синтетичн╕ апаратн╕ дан╕. }
  DialogExpect(Machines[2].CpuModel = '', Failures,
    #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA'');
  DialogExpect(Machines[2].MemoryMiB = 0, Failures,
    #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$CF#$C2#$D3#$D1#$C7' '#$D0#$C1#$CD''''#$D1#$D4#$A6' '#$CE#$C5' '#$CD#$C1#$A4' '#$D7#$C9#$C7#$C1#$C4#$D5#$D7#$C1#$D4#$C9#$D3#$D1'');
  DialogExpect(Machines[2].Firmware = '', Failures,
    #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D2#$C5#$D6#$C9#$CD' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA'');
  DialogExpect(Length(Machines[2].Disks) = 0, Failures,
    #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5' '#$CD#$C1#$A4' '#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'');

  EvidenceForSnapshot(Machines[2], Evidence);
  InstallerBuildStep(Dlg, isHardware, Machines[2], Evidence);
  DialogExpect(DialogContains(Dlg, #$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
    #$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2' '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA'');
  DialogExpect(DialogContains(Dlg, #$F0#$C1#$CD''''#$D1#$D4#$D8': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
    #$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' 0 '#$ED#$A6#$E2' '#$D1#$CB' '#$D7#$C9#$CD#$A6#$D2#$D1#$CE#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'');
  DialogExpect(DialogContains(Dlg, #$F0#$D2#$CF#$DB#$C9#$D7#$CB#$C1': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
    #$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9' '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA'');
  DialogExpect(DialogContains(Dlg, #$F3#$C8#$C5#$CD#$C1' '#$D4#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
    #$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A4' '#$D0#$CF#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' report '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C5'');
  DialogExpect(DialogContains(Dlg, #$E4#$C9#$D3#$CB#$C9': '#$C4#$C1#$CE#$C9#$C8' '#$CE#$C5#$CD#$C1#$A4' - '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'.'), Failures,
    #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6' '#$C4#$C9#$D3#$CB#$C9' '#$CE#$C5' '#$D0#$CF#$C4#$C1#$C0#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$D5#$D3#$D0#$A6#$DB#$CE#$CF' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$A6'');

  { Св╕жий зв╕т без ID не може активувати "Дал╕". }
  Snapshot := Machines[0];
  Snapshot.ReportId := '';
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isHardware, Snapshot, Evidence),
    Failures, #$D3#$D7#$A6#$D6#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$C2#$C5#$DA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1' '#$C2#$CC#$CF#$CB#$D5#$A4' "'#$E4#$C1#$CC#$A6'"');
  DialogExpect(Pos(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1'',
    LowerCase(InstallerNextBlockReason(isHardware, Snapshot, Evidence))) > 0,
    Failures, #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' ID '#$DA#$D7#$A6#$D4#$D5' '#$CD#$C1#$A4' '#$CF#$CB#$D2#$C5#$CD#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$CE#$CE#$D1'');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    #$C4#$A6#$C1#$CC#$CF#$C7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$D7#$A6#$D4#$D5' '#$C2#$C5#$DA' ID');

  for MachineIndex := 0 to High(Machines) do
  begin
    EvidenceForSnapshot(Machines[MachineIndex], Evidence);
    for Step := Low(TInstallerStep) to High(TInstallerStep) do
    begin
      InstallerBuildStep(Dlg, Step, Machines[MachineIndex], Evidence);
      DialogExpect(Dlg.Count > 0, Failures,
        Names[MachineIndex] + ': '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CB#$CF#$D6#$CE#$CF#$C7#$CF' '#$CB#$D2#$CF#$CB#$D5' '#$CD#$C1#$A4' '#$D7#$CD#$A6#$D3#$D4'');
      DialogExpect(Dlg.Count <= CtlMax, Failures,
        Names[MachineIndex] + ': '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 16 '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6#$D7'');
      if (MachineIndex = 2) and (Step = isHardware) then
      begin
        DialogExpect(DialogContains(Dlg, #$F0#$D2#$CF#$C3#$C5#$D3#$CF#$D2': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
          #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA'');
        DialogExpect(DialogContains(Dlg, #$F0#$C1#$CD''''#$D1#$D4#$D8': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
          #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C1'');
        DialogExpect(DialogContains(Dlg, #$F0#$D2#$CF#$DB#$C9#$D7#$CB#$C1': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
          #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C1'');
        DialogExpect(DialogContains(Dlg, #$F3#$C8#$C5#$CD#$C1' '#$D4#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF': '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''), Failures,
          #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$D3#$C8#$C5#$CD#$C1' '#$D4#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CD#$C9'');
        DialogExpect(not DialogContains(Dlg, 'Synthetic'), Failures,
          #$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$C8#$C1#$D2#$C1#$CB#$D4#$C5#$D2#$C9#$D3#$D4#$C9#$CB#$C9' '#$A6#$CE#$DB#$CF#$A7' '#$CD#$C1#$DB#$C9#$CE#$C9'');
      end;
      if not InstallerStepAllowsNext(Step, Machines[MachineIndex], Evidence) then
      begin
        DialogExpect(InstallerNextBlockReason(Step, Machines[MachineIndex], Evidence) <> '',
          Failures, Names[MachineIndex] + ': '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C5' "'#$E4#$C1#$CC#$A6'" '#$CD#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');
        if Step <> isSummary then
          DialogExpect(DialogHasDisabledReason(Dlg),
            Failures, Names[MachineIndex] + ': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1' '#$D7#$C9#$C4#$C9#$CD#$C1' '#$D7' '#$C4#$A6#$C1#$CC#$CF#$DA#$A6'');
      end;
    end;
  end;

  EvidenceForSnapshot(Machines[1], Evidence);
  InstallerInit(State, Evidence);
  DialogExpect(InstallerHandleCommand(State, icNext), Failures,
    #$D3#$D7#$A6#$D6#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$D0#$C5#$D2#$C5#$D7#$CF#$C4#$C9#$D4#$D8' '#$CE#$C1' '#$CB#$D2#$CF#$CB' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');
  DialogExpect(State.Current = isProfile, Failures,
    #$D0#$A6#$D3#$CC#$D1' '#$DA#$D7#$A6#$D4#$D5' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CD' '#$A4' '#$CB#$D2#$CF#$CB' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');
  DialogExpect(not InstallerCommandEnabled(State, icNext), Failures,
    #$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' "'#$E4#$C1#$CC#$A6'" '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'');
  DialogExpect(not InstallerHandleCommand(State, icNext), Failures,
    #$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$C4#$CF' '#$C3#$A6#$CC#$A6'/'#$DA#$C7#$CF#$C4#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  DialogExpect(State.Current = isProfile, Failures,
    #$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$CB#$D2#$CF#$C3#$A6' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');

  Snapshot := Machines[0];
  SetLength(Snapshot.Disks, 29);
  for MachineIndex := 0 to High(Snapshot.Disks) do
  begin
    Snapshot.Disks[MachineIndex].Name := '/dev/sd' + IntToStr(MachineIndex);
    Snapshot.Disks[MachineIndex].Model := 'Synthetic disk';
    Snapshot.Disks[MachineIndex].IdentityEvaluated := True;
    Snapshot.Disks[MachineIndex].IdentityMatched := True;
    Snapshot.Disks[MachineIndex].Removable := False;
  end;
  Snapshot.SelectedDiskIndex := 0;
  EvidenceForSnapshot(Snapshot, Evidence);
  Pages := InstallerDiskPageCount(Snapshot);
  DialogExpect(Pages = 3, Failures, #$C4#$CF#$D7#$C7#$C9#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$C4#$A6#$CC#$C9#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$D4#$D2#$C9' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9'');
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence, 2);
  DialogExpect(DialogContains(Dlg, #$F3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' 3 '#$A6#$DA' 3'), Failures,
    #$C4#$A6#$C1#$CC#$CF#$C7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CE#$CF#$CD#$C5#$D2' '#$D0#$CF#$D4#$CF#$DE#$CE#$CF#$A7' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9' '#$C4#$C9#$D3#$CB#$A6#$D7'');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence, 2);
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckList then
    begin
      Dlg.Focus := MachineIndex;
      Dlg.Ctl[MachineIndex].Sel := 0;
      Break;
    end;
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    #$D7#$C9#$C2#$A6#$D2' '#$DA#$A6' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$C4#$C9#$D3#$CB#$C1'');
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckButton then
    begin
      Dlg.Focus := MachineIndex;
      Break;
    end;
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Kind = ckButton), Failures,
    #$C6#$CF#$CB#$D5#$D3' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$C4#$C9#$D3#$CB#$C1' '#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$CE#$C1' '#$CB#$CE#$CF#$D0#$CB#$D5'');
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    #$D7#$C9#$C2#$A6#$D2' '#$C4#$C9#$D3#$CB#$C1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CD' '#$D0#$A6#$D3#$CC#$D1' '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$D5' '#$C6#$CF#$CB#$D5#$D3#$D5' '#$CE#$C1' '#$CB#$CE#$CF#$D0#$CB#$D5'');
  Snapshot := Machines[0];
  Snapshot.SelectedDiskIndex := -1;
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 0) = -1, Failures,
    #$C3#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$CF' '#$C4#$CF' '#$C4#$A6#$A7' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$C1'');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    #$C2#$C5#$DA' '#$D1#$D7#$CE#$CF#$C7#$CF' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$C3#$A6#$CC#$A6' '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  InstallerBuildStep(Dlg, isTarget, Machines[0], Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence),
    Failures, #$D3#$D4#$C1#$D2#$C9#$CA' '#$C4#$CF#$CB#$C1#$DA' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$C3#$A6#$CC#$A6' '#$DA' '#$A6#$CE#$DB#$C9#$CD' '#$A6#$CE#$C4#$C5#$CB#$D3#$CF#$CD'');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, #$DA#$C1#$CD#$A6#$CE#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5' '#$CD#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$CE#$CE#$D1'');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    #$D3#$D4#$C1#$D2#$C9#$CA' '#$C4#$CF#$CB#$C1#$DA' '#$CE#$C5' '#$D7#$A6#$C4#$CF#$C2#$D2#$C1#$D6#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$A6#$CE#$DB#$CF#$A7' '#$C3#$A6#$CC#$A6'');

  EvidenceForSnapshot(Machines[3], Evidence);
  DialogExpect(not HwSelectedDiskAvailable(Machines[3]), Failures,
    #$C4#$C9#$D3#$CB' '#$A6#$DA' '#$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$CF#$C0' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$C0' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$C2#$D5#$D4#$C9' '#$C3#$A6#$CC#$CC#$C0'');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[3], Evidence), Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' '#$C3#$A6#$CC#$A6' '#$C2#$CC#$CF#$CB#$D5#$A4' '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$C4#$CF' '#$D2#$CF#$DA#$CD#$A6#$D4#$CB#$C9'');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[3], Evidence) <> '',
    Failures, #$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$CF#$D3#$D4#$A6' '#$C4#$C9#$D3#$CB#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$D7#$CE#$CF'');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence '#$A6#$CE#$DB#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$C9#$D4#$C9' '#$D0#$CF#$D4#$CF#$DE#$CE#$D5' '#$C3#$A6#$CC#$D8'');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5' evidence '#$CD#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1'');

  Snapshot := Machines[0];
  Snapshot.Disks[0].IdentityEvaluated := False;
  EvidenceForSnapshot(Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$D7#$C1#$D6#$C1#$D4#$C9#$D3#$D1' pass');
  DialogExpect(InstallerNextBlockReason(isTarget, Snapshot, Evidence) <> '',
    Failures, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$CD#$C1#$A4' '#$CF#$CB#$D2#$C5#$CD#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5' '#$C2#$CC#$CF#$CB#$D5#$D7#$C1#$CE#$CE#$D1'');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    #$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$A6#$DA' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF#$C0' '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$C0' '#$D1#$D7#$CE#$CF' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA'');
  DialogExpect(not Snapshot.Disks[0].IdentityEvaluated, Failures,
    #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$DA#$CE#$A6#$CD#$CB#$C1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' "'#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'", '#$C1' '#$CE#$C5' pass');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence '#$A6#$CE#$DB#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CC#$D1' '#$D0#$CF#$D4#$CF#$DE#$CE#$CF#$A7' '#$C3#$A6#$CC#$A6'');

  InstallerBuildStep(Dlg, isSummary, Machines[0], Evidence);
  DialogExpect(Dlg.CancelCmd = InstCmdBack, Failures,
    'Esc '#$CE#$C1' '#$D0#$A6#$C4#$D3#$D5#$CD#$CB#$D5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$C1#$DA#$C1#$C4'');
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Cmd = InstCmdBack), Failures,
    #$C6#$CF#$CB#$D5#$D3' '#$D0#$A6#$C4#$D3#$D5#$CD#$CB#$D5' '#$D3#$D4#$CF#$A7#$D4#$D8' '#$CE#$C1' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$A6#$CA' '#$CB#$CF#$CD#$C1#$CE#$C4#$A6' "'#$EE#$C1#$DA#$C1#$C4'"');
  for MachineIndex := 0 to Dlg.Count - 1 do
    DialogExpect(Dlg.Ctl[MachineIndex].Cmd <> InstCmdCancel, Failures,
      #$CE#$C1' '#$D0#$A6#$C4#$D3#$D5#$CD#$CB#$D5' '#$CE#$C5#$CD#$C1#$A4' '#$CE#$C5#$DE#$C9#$CE#$CE#$CF#$A7' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'"');

  { Backend metadata must be bound to this exact report and profile. }
  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportId := 'fixture-other-report';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    #$DE#$D5#$D6#$C9#$CA' report ID '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$CB#$D2#$CF#$CB' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');
  DialogExpect(Pos(#$A6#$CE#$DB#$CF#$CD#$D5' '#$DA#$D7#$A6#$D4#$D5'', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' report ID '#$CD#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');
  InstallerBuildStep(Dlg, isHardware, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' report ID '#$D7#$C9#$C4#$CE#$CF' '#$D7' '#$C4#$A6#$C1#$CC#$CF#$DA#$A6'');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportSchemaVersion := 'fixture-other-schema';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    #$DE#$D5#$D6#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'');
  DialogExpect(Pos(#$D7#$C5#$D2#$D3#$A6#$A7' '#$D3#$C8#$C5#$CD#$C9'', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' schema version '#$CD#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ProfileSlug := 'fixture/other-profile';
  DialogExpect(not InstallerStepAllowsNext(isProfile, Machines[0], Evidence), Failures,
    'backend evidence '#$A6#$CE#$DB#$CF#$C7#$CF' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$C3#$A6#$CC#$A6'');
  DialogExpect(Pos(#$A6#$CE#$DB#$CF#$CD#$D5' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$CF#$CD#$D5' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'', InstallerNextBlockReason(
    isProfile, Machines[0], Evidence)) > 0, Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' profile slug '#$CD#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$D5' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'');
  InstallerBuildStep(Dlg, isProfile, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    #$CE#$C5#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$CE#$A6#$D3#$D4#$D8' profile slug '#$D7#$C9#$C4#$CE#$CF' '#$D7' '#$C4#$A6#$C1#$CC#$CF#$DA#$A6'');

  Provider := TStaticHwProvider.Create(Machines[0]);
  try
    Snapshot := Provider.Snapshot;
    DialogExpect(Snapshot.Report = hrsFresh, Failures,
      #$C1#$C2#$D3#$D4#$D2#$C1#$CB#$D4#$CE#$C9#$CA' provider '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C7#$CF#$D4#$CF#$D7#$C9#$CA' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$C2#$C5#$DA' '#$C6#$C1#$CA#$CC#$CF#$D7#$CF#$C7#$CF' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'');
    DialogExpect(Snapshot.ReportId = Machines[0].ReportId, Failures,
      'provider '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' report ID');
  finally
    Provider.Free;
  end;

  Result := Failures = '';
end;

end.
