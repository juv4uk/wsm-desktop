{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подання ╕нсталятора поверх системних контрол╕в Вишн╕.

  Цей unit працю╓ з TDialog, який належить системному шару. В╕н не створю╓
  top-level window, menu, framebuffer, event queue або event loop. Система
  виклика╓ Build/Paint/Key/Click у межах власного lifecycle; малювання й
  маршрутизац╕я вводу делегуються vy_ctrl безпосередньо.
}
{$mode objfpc}{$H+}
unit vy_install_view;

interface

uses
  vy_ctrl,
  vy_frame,
  vy_install,
  vy_wm;

const
  InstallerViewCommandBase = CmdAppBase + 24;

function InstallerViewCommandCode(Command: TInstallerCommand): LongInt;


procedure InstallerViewBuild(var View: TDialog; const State: TInstallerState);

procedure InstallerViewPaint(var Frame: TFrame; X, Y: LongInt;
  const View: TDialog; Active: Boolean);
function InstallerViewKey(var View: TDialog; Key, Mods: LongInt): Boolean;
function InstallerViewClick(var View: TDialog; X, Y: LongInt): Boolean;
function InstallerViewSelfTest(out Failures, FrameFingerprint: string): Boolean;

{ Обр╕за╓ рядок до MaxBytes, не розриваючи UTF-8 символ навп╕л.
  Винесено в interface, бо це ╓дина частина в╕зуально╖ частини
  ╕нсталятора, яку можна перев╕рити без кадру. }
function Utf8Prefix(const Value: string; MaxBytes: LongInt): string;

implementation

uses
  SysUtils,
  vy_events,
  vy_region,
  vy_text;

function InstallerViewCommandCode(Command: TInstallerCommand): LongInt;
begin
  Result := InstallerViewCommandBase + Ord(Command);
end;

function Utf8Prefix(const Value: string; MaxBytes: LongInt): string;
var
  Count: LongInt;
begin
  Count := Length(Value);
  if Count > MaxBytes then
    Count := MaxBytes;
  while (Count > 0) and (Count < Length(Value)) and
        ((Ord(Value[Count + 1]) and $C0) = $80) do
    Dec(Count);
  Result := Copy(Value, 1, Count);
end;

function ViewLabel(const Value: string): string;
begin
  if Length(Value) <= 60 then
    Result := Value
  else
    Result := Utf8Prefix(Value, 57) + '...';
end;

function NextUtf8Chunk(const Value: string; Start: LongInt;
  MaxBytes: LongInt; out Count: LongInt): string;
begin
  Count := Length(Value) - Start + 1;
  if Count > MaxBytes then
    Count := MaxBytes;
  while (Count > 0) and (Start + Count <= Length(Value)) and
        ((Ord(Value[Start + Count]) and $C0) = $80) do
    Dec(Count);
  if Count = 0 then
    Count := 1;
  Result := Copy(Value, Start, Count);
end;

procedure AddDetailItems(var View: TDialog; ListIndex: LongInt;
  const Details, EmptyText: string);
var
  Start, Finish, ChunkLength, ChunkSize: LongInt;
  Fact, Chunk: string;
begin
  if Details = '' then
  begin
    DlgListAdd(View, ListIndex, EmptyText);
    Exit;
  end;

  Start := 1;
  while (Start <= Length(Details)) and
        (View.Ctl[ListIndex].ItemCount < ListMax) do
  begin
    Finish := Start;
    while (Finish <= Length(Details)) and (Details[Finish] <> ';') do
      Inc(Finish);
    Fact := Trim(Copy(Details, Start, Finish - Start));
    if Fact <> '' then
    begin
      ChunkLength := 0;
      while (ChunkLength < Length(Fact)) and
            (View.Ctl[ListIndex].ItemCount < ListMax) do
      begin
        Chunk := NextUtf8Chunk(Fact, ChunkLength + 1, 44, ChunkSize);
        DlgListAdd(View, ListIndex, Chunk);
        Inc(ChunkLength, ChunkSize);
      end;
    end;
    Start := Finish + 1;
  end;

  if View.Ctl[ListIndex].ItemCount = 0 then
    DlgListAdd(View, ListIndex, EmptyText);
end;

function ReportCaption(const Evidence: TInstallerEvidence): string;
var
  Prefix: string;
begin
  if not Evidence.ReportPresent then
    Exit(#$FA#$D7#$A6#$D4': '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'');
  if Evidence.ReportFresh then
    Prefix := #$D3#$D7#$A6#$D6#$C9#$CA''
  else
    Prefix := #$DA#$C1#$D3#$D4#$C1#$D2#$A6#$D7'';
  Result := #$FA#$D7#$A6#$D4' ' + Evidence.ReportId + ' / ' +
    Evidence.ReportSchemaVersion + ' - ' + Prefix;
end;

function ProfileCaption(const Evidence: TInstallerEvidence): string;
var
  Name: string;
begin
  { Короткий стаб╕льний ╕дентиф╕катор проф╕лю ма╓ бути видимим першим;
    стан вал╕дац╕╖ не повинен вит╕сняти його обр╕занням п╕дпису. }
  Name := Trim(Evidence.ProfileSlug);
  if Name = '' then
    Name := Trim(Evidence.ProfileVendor + ' ' + Evidence.ProfileModel);
  if Name = '' then
    Name := #$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'';
  Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8': ' + Name + ' - ' +
    InstallerProfileStateText(Evidence.ProfileState);
end;

procedure AddEvidenceGroup(var View: TDialog; ListIndex: LongInt;
  const Category, Details, EmptyText: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Utf8Prefix(Category, 47));
  AddDetailItems(View, ListIndex, Details, EmptyText);
end;

procedure AddMetadataValue(var View: TDialog; ListIndex: LongInt;
  const Caption, Value: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Utf8Prefix(Caption, 47));
  AddDetailItems(View, ListIndex, Value, #$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
end;

procedure InstallerViewBuild(var View: TDialog; const State: TInstallerState);
var
  ListIndex, CancelButton, BackButton: LongInt;
  ConsentIndexText, ConsentPurpose: string;
begin
  DlgInit(View);
  View.CancelCmd := InstallerViewCommandCode(icCancel);

  DlgLabel(View, 0, 0,
    ViewLabel('WSM - '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': ' + InstallerStepTitle(State.Current)));
  DlgLabel(View, 0, 10, ViewLabel(ReportCaption(State.Evidence)));
  DlgLabel(View, 0, 20, ViewLabel(ProfileCaption(State.Evidence)));

  { Один системний список; довг╕ значення розбиваються на рядки <=47 байт╕в. }
  ListIndex := DlgList(View, 0, 31, 360, 70);
  case State.Current of
    isHardware:
      begin
        AddEvidenceGroup(View, ListIndex, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'',
          State.Evidence.ConfirmedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddEvidenceGroup(View, ListIndex, #$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1'',
          State.Evidence.KnownLimitationsDetails, #$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$A6'');
        AddEvidenceGroup(View, ListIndex, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1'',
          State.Evidence.NotAssessedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddMetadataValue(View, ListIndex, #$B6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$D7#$A6#$D4#$D5'',
          State.Evidence.ReportId);
        AddMetadataValue(View, ListIndex, #$F7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' '#$DA#$D7#$A6#$D4#$D5'',
          State.Evidence.ReportSchemaVersion);
      end;
    isProfile:
      begin
        AddEvidenceGroup(View, ListIndex, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'',
          State.Evidence.ConfirmedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddEvidenceGroup(View, ListIndex, #$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1'',
          State.Evidence.KnownLimitationsDetails, #$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$A6'');
        AddEvidenceGroup(View, ListIndex, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1'',
          State.Evidence.NotAssessedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'',
          State.Evidence.ProfileSourceDigest);
        AddMetadataValue(View, ListIndex, #$FA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'',
          State.Evidence.ProfileMatchDetails);
      end;
    isTarget:
      begin
        if State.Evidence.TargetIdentityCaptured then
          AddMetadataValue(View, ListIndex, #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C3#$A6#$CC#$A6'',
            #$DA#$C1#$C6#$A6#$CB#$D3#$CF#$D7#$C1#$CE#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0'; '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$D5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$C1'')
        else
          AddMetadataValue(View, ListIndex, #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C3#$A6#$CC#$A6'',
            #$CE#$C5' '#$DA#$C1#$C6#$A6#$CB#$D3#$CF#$D7#$C1#$CE#$C1'');
        AddMetadataValue(View, ListIndex, #$FA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'',
          State.Evidence.ProfileMatchDetails);
        AddEvidenceGroup(View, ListIndex, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1'',
          State.Evidence.NotAssessedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
      end;
    isPartition:
      begin
        if State.Evidence.PlanPreviewAvailable then
          AddMetadataValue(View, ListIndex, #$F3#$D4#$C1#$CE' '#$D0#$CC#$C1#$CE#$D5'',
            #$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'')
        else
          AddMetadataValue(View, ListIndex, #$F3#$D4#$C1#$CE' '#$D0#$CC#$C1#$CE#$D5'',
            #$D0#$CC#$C1#$CE' '#$CE#$C5' '#$D3#$C6#$CF#$D2#$CD#$CF#$D7#$C1#$CE#$CF'');
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5'',
          State.Evidence.PlanDigest);
        AddEvidenceGroup(View, ListIndex, #$F7#$A6#$C4#$CF#$CD#$A6' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1'',
          State.Evidence.KnownLimitationsDetails, #$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$A6'');
        AddEvidenceGroup(View, ListIndex, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1'',
          State.Evidence.NotAssessedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
      end;
    isConsent:
      begin
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5'',
          State.Evidence.PlanDigest);
        if State.Evidence.ConsentStepIndex > 0 then
          ConsentIndexText := IntToStr(State.Evidence.ConsentStepIndex)
        else
          ConsentIndexText := #$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'';
        ConsentPurpose := #$EB#$D2#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9' ' + ConsentIndexText + ': ' +
          State.Evidence.ConsentStepPurpose;
        AddMetadataValue(View, ListIndex, #$F0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'',
          ConsentPurpose);
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'',
          State.Evidence.ConsentStepDigest);
      end;
    isSummary:
      begin
        AddEvidenceGroup(View, ListIndex, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF'',
          State.Evidence.ConfirmedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddEvidenceGroup(View, ListIndex, #$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1'',
          State.Evidence.KnownLimitationsDetails, #$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$A6'');
        AddEvidenceGroup(View, ListIndex, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1'',
          State.Evidence.NotAssessedDetails, #$C4#$C5#$D4#$C1#$CC#$A6' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'');
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5'',
          State.Evidence.PlanDigest);
        AddMetadataValue(View, ListIndex, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'',
          State.Evidence.ConsentStepDigest);
      end;
  end;

  DlgLabel(View, 0, 105,
    ViewLabel(#$F2#$C5#$D6#$C9#$CD': ' + InstallerPreviewOnlyReason(State)));

  BackButton := -1;
  CancelButton := -1;
  if InstallerCommandEnabled(State, icBack) then
    BackButton := DlgButton(View, 0, 216, 50, InstallerCommandLabel(icBack),
      InstallerViewCommandCode(icBack), False);
  if InstallerCommandEnabled(State, icNext) then
    DlgButton(View, 54, 216, 50, InstallerCommandLabel(icNext),
      InstallerViewCommandCode(icNext), False);
  if InstallerCommandEnabled(State, icPreview) then
    DlgButton(View, 108, 216, 72, #$F0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'',
      InstallerViewCommandCode(icPreview), False);
  if InstallerCommandEnabled(State, icJournal) then
    DlgButton(View, 184, 216, 54, InstallerCommandLabel(icJournal),
      InstallerViewCommandCode(icJournal), False);
  if InstallerCommandEnabled(State, icCancel) then
  begin
    CancelButton := DlgButton(View, 242, 216, 64,
      InstallerCommandLabel(icCancel), InstallerViewCommandCode(icCancel), False);
    View.CancelCmd := InstallerViewCommandCode(icCancel);
  end
  else if BackButton >= 0 then
    View.CancelCmd := InstallerViewCommandCode(icBack);

  { Безпечний фокус: "Скасувати", а на останньому кроц╕ - "Назад". }
  if CancelButton >= 0 then
    View.Focus := CancelButton
  else if BackButton >= 0 then
    View.Focus := BackButton;
end;


procedure InstallerViewPaint(var Frame: TFrame; X, Y: LongInt;
  const View: TDialog; Active: Boolean);
begin
  DlgPaint(Frame, X, Y, View, Active);
end;

function InstallerViewKey(var View: TDialog; Key, Mods: LongInt): Boolean;
begin
  Result := DlgKey(View, Key, Mods);
end;

function InstallerViewClick(var View: TDialog; X, Y: LongInt): Boolean;
begin
  { X/Y в╕дносн╕ до початку вм╕сту, як визначено системним vy_ctrl. }
  Result := DlgClick(View, X, Y);
end;

const
  InstallerGoldenFrameFingerprint = '492E9C17';

{$push}
{$Q-}
function FrameFingerprintOf(const Frame: TFrame): string;
var
  Hash: LongWord;
  I: LongInt;
begin
  { FNV-1a over dimensions and exact packed pixel bytes. This is a golden
    fingerprint of the system-rendered frame, not a textual approximation. }
  Hash := $811C9DC5;
  Hash := (Hash xor Byte(Frame.Width and $FF)) * LongWord(16777619);
  Hash := (Hash xor Byte((Frame.Width shr 8) and $FF)) * LongWord(16777619);
  Hash := (Hash xor Byte(Frame.Height and $FF)) * LongWord(16777619);
  Hash := (Hash xor Byte((Frame.Height shr 8) and $FF)) * LongWord(16777619);
  Hash := (Hash xor Byte(Frame.Stride and $FF)) * LongWord(16777619);
  for I := 0 to High(Frame.Bits) do
    Hash := (Hash xor Frame.Bits[I]) * LongWord(16777619);
  Result := IntToHex(Hash, 8);
end;
{$pop}

procedure ViewFailure(var Failures: string; const Message: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + Message;
end;

procedure ViewExpect(Condition: Boolean; var Failures: string;
  const Message: string);
begin
  if not Condition then
    ViewFailure(Failures, Message);
end;

function DialogHasText(const View: TDialog; const Needle: string): Boolean;
var
  I, J: LongInt;
begin
  Result := False;
  for I := 0 to View.Count - 1 do
  begin
    if Pos(Needle, View.Ctl[I].Text) > 0 then
      Exit(True);
    for J := 0 to View.Ctl[I].ItemCount - 1 do
      if Pos(Needle, View.Ctl[I].Items[J]) > 0 then
        Exit(True);
  end;
end;

function DialogListsContain(const View: TDialog; const Needle: string): Boolean;
var
  I, J: LongInt;
  Joined: string;
begin
  Joined := '';
  for I := 0 to View.Count - 1 do
    if View.Ctl[I].Kind = ckList then
      for J := 0 to View.Ctl[I].ItemCount - 1 do
        Joined := Joined + Trim(View.Ctl[I].Items[J]);
  Result := Pos(Needle, Joined) > 0;
end;

function InstallerViewSelfTest(out Failures, FrameFingerprint: string): Boolean;
var
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  View: TDialog;
  FullFrame, PartialFrame: TFrame;
  SafeFocus, I, NextButton, InitialSelection: LongInt;
  HasInk: Boolean;
  PartialFingerprint: string;
begin
  Failures := '';
  FrameFingerprint := '';
  InstallerEvidenceClear(Evidence);
  Evidence.ReportPresent := True;
  Evidence.ReportFresh := True;
  Evidence.ProfileSelected := True;
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := True;
  Evidence.TargetIdentityCaptured := True;
  Evidence.PlanPreviewAvailable := True;
  Evidence.JournalAvailable := True;
  Evidence.ReportId := 'fixture-report-view-001';
  Evidence.ReportSchemaVersion := 'hwcheck-fixture-1';
  Evidence.ProfileSlug := 'fixture/vendor-model';
  Evidence.ProfileVendor := 'FixtureVendor';
  Evidence.ProfileModel := 'FixtureModel';
  Evidence.ProfileSourceDigest := 'sha256:' + StringOfChar('b', 64);
  Evidence.ProfileMatchDetails := #$CF#$C4#$C9#$CE' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7'';
  Evidence.PlanDigest := 'sha256:' + StringOfChar('a', 64);
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := #$F3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA' '#$CF#$D0#$C9#$D3' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9' '#$DA' '#$C4#$CF#$D7#$C7#$C9#$CD' '#$D4#$C5#$CB#$D3#$D4#$CF#$CD'; '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$C7#$CF' '#$D4#$C5#$CB#$D3#$D4#$D5' '#$CD#$C1#$A4' '#$CC#$C9#$DB#$C9#$D4#$C9#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD' '#$D0#$A6#$D3#$CC#$D1' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$D2#$D1#$C4#$CB#$A6#$D7'';
  Evidence.ConsentStepDigest := 'sha256:' + StringOfChar('c', 64);
  Evidence.ConfirmedDetails := #$B6#$CE#$D7#$C5#$CE#$D4#$C1#$D2#$C9#$DA#$C1#$C3#$A6#$D1' PCI: '#$D7#$C9#$D1#$D7#$CC#$C5#$CE#$CF'; '#$D4#$CF#$D0#$CF#$CC#$CF#$C7#$A6#$D1' USB: '#$D0#$C5#$D2#$C5#$CC#$A6#$DE#$C5#$CE#$CF'';
  Evidence.KnownLimitationsDetails := #$F0#$D2#$C9#$D3#$CB#$CF#$D2#$C5#$CE#$CE#$D1' '#$C7#$D2#$C1#$C6#$A6#$CB#$C9': '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'';
  Evidence.NotAssessedDetails := #$D0#$D2#$C9#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CE#$D1' '#$D4#$C1' '#$C1#$D5#$C4#$A6#$CF' Wi-Fi';
  InstallerInit(State, Evidence);

  { Крок обладнання: зв╕т ╕ три категор╕╖ доказ╕в. }
  InstallerViewBuild(View, State);
  ViewExpect(View.Count > 0, Failures, #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CD#$C1#$A4' '#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C9'');
  ViewExpect(DialogHasText(View, 'fixture-report-view-001'), Failures,
    #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$D7#$A6#$D4#$D5' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD'');
  ViewExpect(DialogHasText(View, 'fixture/vendor-model'), Failures,
    #$CF#$C2#$D2#$C1#$CE#$C9#$CA' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$C9#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD'');
  ViewExpect(DialogListsContain(View, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF''), Failures,
    #$CB#$C1#$D4#$C5#$C7#$CF#$D2#$A6#$D1' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C9#$C8' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0'');
  ViewExpect(DialogListsContain(View, #$EF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1''), Failures,
    #$CB#$C1#$D4#$C5#$C7#$CF#$D2#$A6#$D1' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$D8' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0'');
  ViewExpect(DialogListsContain(View, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1''), Failures,
    #$CB#$C1#$D4#$C5#$C7#$CF#$D2#$A6#$D1' '#$CE#$C5#$CF#$C3#$A6#$CE#$C5#$CE#$CF#$C7#$CF' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0'');

  { Крок проф╕лю: повний digest джерела та результат з╕ставлення. }
  State.Current := isProfile;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('b', 64)), Failures,
    #$D0#$CF#$D7#$CE#$C9#$CA' digest '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CD#$C1#$A4' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$D4#$C9#$D3#$D1' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'');
  ViewExpect(DialogListsContain(View, #$CF#$C4#$C9#$CE' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7''), Failures,
    #$C4#$C5#$D4#$C1#$CC#$A6' '#$D4#$CF#$DE#$CE#$CF#$C7#$CF' '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CD#$C1#$C0#$D4#$D8' '#$C2#$D5#$D4#$C9' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD#$C9'');

  { Крок розм╕тки: точний digest плану без обр╕зання. }
  State.Current := isPartition;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('a', 64)), Failures,
    #$D0#$CF#$D7#$CE#$C9#$CA' digest '#$D0#$CC#$C1#$CE#$D5' '#$CD#$C1#$A4' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$D4#$C9#$D3#$D1' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'');

  { Крок згоди: призначення та digest конкретного кроку. }
  State.Current := isConsent;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View,
    #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$C6#$D2#$C1#$C7#$CD#$C5#$CE#$D4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$C7#$CF' '#$D4#$C5#$CB#$D3#$D4#$D5''),
    Failures, #$C8#$D7#$A6#$D3#$D4' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$DA#$C7#$CF#$C4#$C9' '#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$D6#$C9#$D4#$C9' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$D2#$D1#$C4#$CB#$A6#$D7'');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('c', 64)), Failures,
    #$D0#$CF#$D7#$CE#$C9#$CA' digest '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9' '#$CD#$C1#$A4' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$D4#$C9#$D3#$D1' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'');

  ViewExpect(View.Count <= CtlMax, Failures,
    #$C4#$A6#$C1#$CC#$CF#$C7' '#$CD#$C1#$A4' '#$D7#$CB#$CC#$C1#$C4#$C1#$D4#$C9#$D3#$D1' '#$D7' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CA' '#$CC#$A6#$CD#$A6#$D4' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$A6#$D7'');
  ViewExpect(View.Focus >= 0, Failures,
    #$C6#$CF#$CB#$D5#$D3' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$C9#$CA' '#$CE#$C1' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$D5' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'');
  SafeFocus := View.Focus;
  ViewExpect((View.Ctl[SafeFocus].Kind = ckButton) and
    (View.Ctl[SafeFocus].Cmd = InstallerViewCommandCode(icCancel)), Failures,
    #$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$C6#$CF#$CB#$D5#$D3' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$CE#$C1' "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'"');

  ViewExpect(InstallerViewKey(View, kTab, 0), Failures,
    'Tab '#$CD#$C1#$A4' '#$CF#$C2#$D2#$CF#$C2#$CC#$D1#$D4#$C9#$D3#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CD' '#$CE#$C1#$C2#$CF#$D2#$CF#$CD' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$A6#$D7'');
  ViewExpect(View.Focus <> SafeFocus, Failures,
    'Tab '#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$C6#$CF#$CB#$D5#$D3' '#$C4#$CF' '#$A6#$CE#$DB#$CF#$C7#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D5'');
  ViewExpect(InstallerViewKey(View, kTab, modShift), Failures,
    'Shift+Tab '#$CD#$C1#$A4' '#$CF#$C2#$D2#$CF#$C2#$CC#$D1#$D4#$C9#$D3#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CD' '#$CE#$C1#$C2#$CF#$D2#$CF#$CD' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$A6#$D7'');
  ViewExpect(View.Focus = SafeFocus, Failures,
    'Shift+Tab '#$CD#$C1#$A4' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$C9' '#$C6#$CF#$CB#$D5#$D3' '#$C4#$CF' "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'"');

  ViewExpect(InstallerViewClick(View, 5, 52), Failures,
    #$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$CD#$C1#$A4' '#$CF#$C2#$D2#$CF#$C2#$CC#$D1#$D4#$C9#$D3#$D1' '#$DE#$C5#$D2#$C5#$DA' vy_ctrl');
  ViewExpect((View.Focus >= 0) and (View.Ctl[View.Focus].Kind = ckList),
    Failures, #$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$C4#$C1#$D4#$C9' '#$CA#$CF#$CD#$D5' '#$C6#$CF#$CB#$D5#$D3'');
  InitialSelection := View.Ctl[View.Focus].Sel;

  ViewExpect(InstallerViewKey(View, kDown, 0), Failures,
    #$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D7#$CE#$C9#$DA' '#$CD#$C1#$A4' '#$CF#$C2#$D2#$CF#$C2#$CC#$D1#$D4#$C9' '#$D7#$C9#$C2#$A6#$D2' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'');
  if View.Focus >= 0 then
    ViewExpect(View.Ctl[View.Focus].Sel <> InitialSelection, Failures,
      #$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D7#$CE#$C9#$DA' '#$CD#$C1#$A4' '#$DA#$CD#$A6#$CE#$C9#$D4#$C9' '#$D7#$C9#$C2#$D2#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'');

  NextButton := -1;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckButton) and
       (View.Ctl[I].Cmd = InstallerViewCommandCode(icNext)) then
      NextButton := I;
  ViewExpect(NextButton >= 0, Failures,
    #$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C4#$A6#$D1' "'#$E4#$C1#$CC#$A6'" '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C0' '#$CB#$CE#$CF#$D0#$CB#$CF#$C0'');
  if NextButton >= 0 then
  begin
    View.Focus := NextButton;
    ViewExpect(InstallerViewKey(View, kEnter, 0), Failures,
      'Enter '#$CD#$C1#$A4' '#$C1#$CB#$D4#$C9#$D7#$D5#$D7#$C1#$D4#$C9' '#$D3#$C6#$CF#$CB#$D5#$D3#$CF#$D7#$C1#$CE#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'');
    ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icNext), Failures,
      'Enter '#$CD#$C1#$A4' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' "'#$E4#$C1#$CC#$A6'"');
  end;
  ViewExpect(InstallerViewKey(View, kEsc, 0), Failures,
    'Esc '#$CD#$C1#$A4' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$D4#$C9' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$C4#$A6#$C1#$CC#$CF#$C7#$D5'');
  ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icCancel), Failures,
    'Esc '#$CD#$C1#$A4' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$D4#$C9' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2', '#$DD#$CF' '#$CA' '#$CD#$C5#$CE#$C0' "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'"');

  { Повний кадр ╕ в╕дс╕чене перемалювання мають зб╕гатися поб╕тово. }
  FrameInit(FullFrame, 380, 260);
  InstallerViewPaint(FullFrame, 4, 4, View, True);
  FrameFingerprint := FrameFingerprintOf(FullFrame);
  ViewExpect(FrameFingerprint = InstallerGoldenFrameFingerprint, Failures,
    #$CB#$C1#$C4#$D2' '#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2#$C1' '#$CD#$C1#$A4' '#$DA#$C2#$A6#$C7#$C1#$D4#$C9#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CF#$CD' ' + InstallerGoldenFrameFingerprint +
    '; '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF' ' + FrameFingerprint);

  FrameInit(PartialFrame, 380, 260);
  PartialFrame.ClipOn := True;
  RgnClear(PartialFrame.Clip);
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 0, 380, 194));
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 200, 380, 260));
  InstallerViewPaint(PartialFrame, 4, 4, View, True);
  PartialFingerprint := FrameFingerprintOf(PartialFrame);
  ViewExpect(PartialFingerprint = FrameFingerprint, Failures,
    #$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$C4#$C1#$D7#$C1#$D4#$C9' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$CB#$C1#$C4#$D2', '#$DD#$CF' '#$CA' '#$D0#$CF#$D7#$CE#$C5'');

  HasInk := False;
  for I := 0 to High(FullFrame.Bits) do
    if FullFrame.Bits[I] <> 0 then
    begin
      HasInk := True;
      Break;
    end;
  ViewExpect(HasInk, Failures,
    #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' vy_ctrl '#$CD#$C1#$A4' '#$D3#$D4#$D7#$CF#$D2#$C0#$D7#$C1#$D4#$C9' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2'');

  Result := Failures = '';
end;

end.
