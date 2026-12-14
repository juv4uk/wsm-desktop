{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Подання інсталятора поверх системних контролів Вишні.

  Цей unit працює з TDialog, який належить системному шару. Він не створює
  top-level window, menu, framebuffer, event queue або event loop. Система
  викликає Build/Paint/Key/Click у межах власного lifecycle; малювання й
  маршрутизація вводу делегуються vy_ctrl безпосередньо.
}
{$mode objfpc}{$H+}{$codepage UTF8}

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
  AddDetailItems(View, ListIndex, Value, 'значення не передано');
end;

procedure InstallerViewBuild(var View: TDialog; const State: TInstallerState);
var
  ListIndex, CancelButton, BackButton: LongInt;
  ConsentIndexText, ConsentPurpose: string;
begin
  DlgInit(View);
  View.CancelCmd := InstallerViewCommandCode(icCancel);

  DlgLabel(View, 0, 0,
    ViewLabel('WSM — Інсталятор: ' + InstallerStepTitle(State.Current)));
  DlgLabel(View, 0, 10, ViewLabel(ReportCaption(State.Evidence)));
  DlgLabel(View, 0, 20, ViewLabel(ProfileCaption(State.Evidence)));

  { Один системний список; довгі значення розбиваються на рядки <=47 байтів. }
  ListIndex := DlgList(View, 0, 31, 360, 70);
  case State.Current of
    isHardware:
      begin
        AddEvidenceGroup(View, ListIndex, 'Підтверджено',
          State.Evidence.ConfirmedDetails, 'деталі не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлені');
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
        AddMetadataValue(View, ListIndex, 'Ідентифікатор звіту',
          State.Evidence.ReportId);
        AddMetadataValue(View, ListIndex, 'Версія схеми звіту',
          State.Evidence.ReportSchemaVersion);
      end;
    isProfile:
      begin
        AddEvidenceGroup(View, ListIndex, 'Підтверджено',
          State.Evidence.ConfirmedDetails, 'деталі не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлені');
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
        AddMetadataValue(View, ListIndex, 'Джерело профілю: digest',
          State.Evidence.ProfileSourceDigest);
        AddMetadataValue(View, ListIndex, 'Зіставлення профілю',
          State.Evidence.ProfileMatchDetails);
      end;
    isTarget:
      begin
        if State.Evidence.TargetIdentityCaptured then
          AddMetadataValue(View, ListIndex, 'Ідентичність цілі',
            'зафіксована системою; повторна перевірка належить backend')
        else
          AddMetadataValue(View, ListIndex, 'Ідентичність цілі',
            'не зафіксована');
        AddMetadataValue(View, ListIndex, 'Зіставлення профілю',
          State.Evidence.ProfileMatchDetails);
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
      end;
    isPartition:
      begin
        if State.Evidence.PlanPreviewAvailable then
          AddMetadataValue(View, ListIndex, 'Стан плану',
            'попередній перегляд доступний')
        else
          AddMetadataValue(View, ListIndex, 'Стан плану',
            'план не сформовано');
        AddMetadataValue(View, ListIndex, 'Digest плану',
          State.Evidence.PlanDigest);
        AddEvidenceGroup(View, ListIndex, 'Відомі обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлені');
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
      end;
    isConsent:
      begin
        AddMetadataValue(View, ListIndex, 'Digest плану',
          State.Evidence.PlanDigest);
        if State.Evidence.ConsentStepIndex > 0 then
          ConsentIndexText := IntToStr(State.Evidence.ConsentStepIndex)
        else
          ConsentIndexText := 'не передано';
        ConsentPurpose := 'Крок згоди ' + ConsentIndexText + ': ' +
          State.Evidence.ConsentStepPurpose;
        AddMetadataValue(View, ListIndex, 'Призначення кроку згоди',
          ConsentPurpose);
        AddMetadataValue(View, ListIndex, 'Digest кроку згоди',
          State.Evidence.ConsentStepDigest);
      end;
    isSummary:
      begin
        AddEvidenceGroup(View, ListIndex, 'Підтверджено',
          State.Evidence.ConfirmedDetails, 'деталі не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлені');
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
        AddMetadataValue(View, ListIndex, 'Digest плану',
          State.Evidence.PlanDigest);
        AddMetadataValue(View, ListIndex, 'Digest кроку згоди',
          State.Evidence.ConsentStepDigest);
      end;
  end;

  DlgLabel(View, 0, 105,
    ViewLabel('Режим: ' + InstallerPreviewOnlyReason(State)));

  BackButton := -1;
  CancelButton := -1;
  if InstallerCommandEnabled(State, icBack) then
    BackButton := DlgButton(View, 0, 216, 50, InstallerCommandLabel(icBack),
      InstallerViewCommandCode(icBack), False);
  if InstallerCommandEnabled(State, icNext) then
    DlgButton(View, 54, 216, 50, InstallerCommandLabel(icNext),
      InstallerViewCommandCode(icNext), False);
  if InstallerCommandEnabled(State, icPreview) then
    DlgButton(View, 108, 216, 72, 'Перегляд',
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

  { Безпечний фокус: «Скасувати», а на останньому кроці — «Назад». }
  if CancelButton >= 0 then
    View.Focus := CancelButton
  else if BackButton >= 0 then
    View.Focus := BackButton;
end;

procedure InstallerViewPaint(var Frame: TFrame; X, Y: LongInt;
  const View: TDialog; Active: Boolean);
function InstallerViewKey(var View: TDialog; Key, Mods: LongInt): Boolean;
function InstallerViewClick(var View: TDialog; X, Y: LongInt): Boolean;
function InstallerViewSelfTest(out Failures, FrameFingerprint: string): Boolean;

implementation

uses
  SysUtils,
  vy_events,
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
    Exit('Звіт: відсутній');
  if Evidence.ReportFresh then
    Prefix := 'свіжий'
  else
    Prefix := 'застарів';
  Result := 'Звіт ' + Evidence.ReportId + ' / ' +
    Evidence.ReportSchemaVersion + ' — ' + Prefix;
end;

function ProfileCaption(const Evidence: TInstallerEvidence): string;
var
  Name: string;
begin
  Name := Trim(Evidence.ProfileVendor + ' ' + Evidence.ProfileModel);
  if Evidence.ProfileSlug <> '' then
    Name := Trim(Name + ' [' + Evidence.ProfileSlug + ']');
  if Name = '' then
    Name := 'не обрано';
  Result := 'Профіль: ' + InstallerProfileStateText(Evidence.ProfileState) +
    ' — ' + Name;
end;

procedure AddListValue(var View: TDialog; ListIndex: LongInt;
  const Prefix, Value: string; MaxRows: LongInt);
var
  Offset, ChunkSize, RowsAdded, AvailableBytes: LongInt;
  Chunk, RowPrefix, TextValue: string;
begin
  TextValue := Value;
  if Trim(TextValue) = '' then
    TextValue := 'деталі доказів не передано';
  Offset := 1;
  RowsAdded := 0;
  RowPrefix := Prefix;
  while (Offset <= Length(TextValue)) and
        (RowsAdded < MaxRows) and
        (View.Ctl[ListIndex].ItemCount < ListMax) do
  begin
    AvailableBytes := 47 - Length(RowPrefix);
    if AvailableBytes < 8 then
    begin
      RowPrefix := '  ';
      AvailableBytes := 45;
    end;
    Chunk := NextUtf8Chunk(TextValue, Offset, AvailableBytes, ChunkSize);
    DlgListAdd(View, ListIndex, Utf8Prefix(RowPrefix + Chunk, 47));
    Inc(Offset, ChunkSize);
    Inc(RowsAdded);
    RowPrefix := '  ';
  end;
end;

function FirstEvidenceFact(const Details: string): string;
var
  P: LongInt;
begin
  P := Pos(';', Details);
  if P > 0 then
    Result := Trim(Copy(Details, 1, P - 1))
  else
    Result := Trim(Details);
end;

procedure AddEvidenceGroup(var View: TDialog; ListIndex: LongInt;
  const Category: string; Count: LongInt; const Details: string);
var
  Fact: string;
begin
  DlgListAdd(View, ListIndex, Utf8Prefix(
    Category + ' (' + IntToStr(Count) + '):', 47));
  Fact := FirstEvidenceFact(Details);
  if Fact = '' then
    Fact := 'деталі доказів не передано';
  AddListValue(View, ListIndex, '  ', Fact, 1);
end;

procedure InstallerViewBuild(var View: TDialog; const State: TInstallerState);
var
  ListIndex: LongInt;
  ConsentIndexText, ConsentPurpose: string;
begin
  DlgInit(View);
  View.CancelCmd := -1;

  DlgLabel(View, 0, 0,
    ViewLabel('WSM Installer — ' + InstallerStepTitle(State.Current)));
  DlgLabel(View, 0, 10, ViewLabel(ReportCaption(State.Evidence)));
  DlgLabel(View, 0, 20, ViewLabel(ProfileCaption(State.Evidence)));

  { Три класи доказів показані в одному системному списку; Tab/focus,
    scrolling і mouse належать vy_ctrl. }
  ListIndex := DlgList(View, 0, 31, 360, 70);
  AddEvidenceGroup(View, ListIndex, 'Підтверджено',
    State.Evidence.ConfirmedCount, State.Evidence.ConfirmedDetails);
  AddEvidenceGroup(View, ListIndex, 'Обмеження',
    State.Evidence.KnownLimitationsCount, State.Evidence.KnownLimitationsDetails);
  AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
    State.Evidence.NotAssessedCount, State.Evidence.NotAssessedDetails);

  DlgLabel(View, 0, 105, ViewLabel('Profile source: ' +
    State.Evidence.ProfileSourceDigest));
  DlgLabel(View, 0, 115, ViewLabel('Profile match: ' +
    State.Evidence.ProfileMatchDetails));
  DlgLabel(View, 0, 125, ViewLabel('Plan digest: ' +
    State.Evidence.PlanDigest));

  if State.Evidence.ConsentStepIndex > 0 then
    ConsentIndexText := IntToStr(State.Evidence.ConsentStepIndex)
  else
    ConsentIndexText := 'не передано';
  ConsentPurpose := 'Consent step ' + ConsentIndexText + ': ' +
    State.Evidence.ConsentStepPurpose;
  DlgLabel(View, 0, 135, ViewLabel(ConsentPurpose));
  DlgLabel(View, 0, 145, ViewLabel('Consent digest: ' +
    State.Evidence.ConsentStepDigest));

  DlgLabel(View, 0, 176,
    ViewLabel('Режим: ' + InstallerPreviewOnlyReason(State)));

  { Глобальне меню і діалог використовують однакові стабільні command IDs. }
  if InstallerCommandEnabled(State, icBack) then
    DlgButton(View, 0, 216, 50, InstallerCommandLabel(icBack),
      InstallerViewCommandCode(icBack), False);
  if InstallerCommandEnabled(State, icNext) then
    DlgButton(View, 54, 216, 50, InstallerCommandLabel(icNext),
      InstallerViewCommandCode(icNext), True);
  if InstallerCommandEnabled(State, icPreview) then
    DlgButton(View, 108, 216, 72, 'Перегляд',
      InstallerViewCommandCode(icPreview), False);
  if InstallerCommandEnabled(State, icJournal) then
    DlgButton(View, 184, 216, 54, InstallerCommandLabel(icJournal),
      InstallerViewCommandCode(icJournal), False);
  if InstallerCommandEnabled(State, icCancel) then
  begin
    DlgButton(View, 242, 216, 64, InstallerCommandLabel(icCancel),
      InstallerViewCommandCode(icCancel), False);
    View.CancelCmd := InstallerViewCommandCode(icCancel);
  end;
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
  { X/Y відносні до початку вмісту, як визначено системним vy_ctrl. }
  Result := DlgClick(View, X, Y);
end;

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
  Frame: TFrame;
  FirstFocus, I, NextButton: LongInt;
  HasInk: Boolean;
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
  Evidence.ProfileMatchDetails := 'one exact match';
  Evidence.PlanDigest := 'sha256:' + StringOfChar('a', 64);
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := 'fixture destructive step purpose with complete backend metadata display';
  Evidence.ConsentStepDigest := 'sha256:' + StringOfChar('c', 64);
  Evidence.ConfirmedDetails := 'PCI inventory: discovered; USB topology: enumerated';
  Evidence.KnownLimitationsDetails := 'GPU acceleration: not tested';
  Evidence.NotAssessedDetails := 'suspend/resume; Wi-Fi audio';
  InstallerInit(State, Evidence);

  InstallerViewBuild(View, State);
  ViewExpect(View.Count > 0, Failures, 'system control view must contain controls');
  ViewExpect(DialogHasText(View, 'fixture-report-view-001'), Failures,
    'report ID must be visible in the actual system dialog');
  ViewExpect(DialogHasText(View, 'fixture/vendor-model'), Failures,
    'selected hardware profile must be visible in the actual system dialog');
  ViewExpect(DialogHasText(View, 'one exact match'), Failures,
    'strict profile match detail must be visible');
  ViewExpect(DialogListsContain(View, '4 — fixture destructive step purpose with complete backend metadata display'), Failures,
    'complete consent step purpose must survive list line wrapping');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('b', 64)), Failures,
    'full profile source digest must survive list line wrapping');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('a', 64)), Failures,
    'full plan digest must survive list line wrapping');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('c', 64)), Failures,
    'full consent step digest must survive list line wrapping');

  ViewExpect(DialogHasText(View, 'Підтверджено'), Failures,
    'confirmed evidence category must be shown in the shared list');
  ViewExpect(DialogHasText(View, 'Обмеження'), Failures,
    'known limitations evidence category must be shown in the shared list');
  ViewExpect(DialogHasText(View, 'Не оцінювалося'), Failures,
    'not-assessed evidence category must be shown in the shared list');
  ViewExpect(View.Focus >= 0, Failures, 'first focusable system control must receive focus');
  FirstFocus := View.Focus;

  ViewExpect(InstallerViewKey(View, kTab, 0), Failures,
    'Tab must be handled by the system control toolkit');
  ViewExpect(View.Focus <> FirstFocus, Failures,
    'Tab must move focus to the next evidence list');
  ViewExpect(InstallerViewKey(View, kTab, modShift), Failures,
    'Shift+Tab must be handled by the system control toolkit');
  ViewExpect(View.Focus = FirstFocus, Failures,
    'Shift+Tab must return focus to the first evidence list');

  ViewExpect(InstallerViewClick(View, 5, 52), Failures,
    'mouse click in the first evidence list must be handled by vy_ctrl');
  ViewExpect(View.Focus = FirstFocus, Failures,
    'mouse click must focus the clicked system control');

  ViewExpect(InstallerViewKey(View, kDown, 0), Failures,
    'arrow navigation in an evidence list must be handled');
  ViewExpect(View.Ctl[FirstFocus].Sel = 1, Failures,
    'arrow navigation must move the list selection');

  ViewExpect(View.Count <= CtlMax, Failures,
    'installer view must fit the system control capacity');
  NextButton := -1;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckButton) and
       (View.Ctl[I].Cmd = InstallerViewCommandCode(icNext)) then
      NextButton := I;
  ViewExpect(NextButton >= 0, Failures,
    'the available Next action must be a system dialog button');
  if NextButton >= 0 then
  begin
    View.Focus := NextButton;
    ViewExpect(InstallerViewKey(View, kEnter, 0), Failures,
      'Enter must activate the focused system dialog action');
    ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icNext), Failures,
      'Enter must return the standard Next app-command identifier');
  end;
  ViewExpect(InstallerViewKey(View, kEsc, 0), Failures,
    'Esc must resolve through the system dialog cancel command');
  ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icCancel), Failures,
    'Esc must return the same Cancel command as the global menu');

  FrameInit(Frame, 380, 260);
  InstallerViewPaint(Frame, 4, 4, View, True);
  FrameFingerprint := FrameFingerprintOf(Frame);
  HasInk := False;
  for I := 0 to High(Frame.Bits) do
    if Frame.Bits[I] <> 0 then
    begin
      HasInk := True;
      Break;
    end;
  ViewExpect(HasInk, Failures,
    'system vy_ctrl painting must draw a non-empty installer evidence view');

  Result := Failures = '';
end;

end.
