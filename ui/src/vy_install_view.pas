{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подання ╕нсталятора поверх системних контрол╕в Вишн╕.

  Цей unit працю╓ з TDialog, який належить системному шару. В╕н не створю╓
  top-level window, menu, framebuffer, event queue або event loop. Система
  виклика╓ Build/Paint/Key/Click у межах власного lifecycle; малювання й
  маршрутизац╕я вводу делегуються vy_ctrl безпосередньо.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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

{ Обр╕за╓ рядок до MaxBytes байт╕в. Внутр╕шн╕й текст - KOI8-U: один байт
  це одна л╕тера, тому межа байта завжди межа л╕тери й розривати н╕чого.
  Винесено в interface, бо це ╓дина частина в╕зуально╖ частини
  ╕нсталятора, яку можна перев╕рити без кадру. }
function Koi8UPrefix(const Value: string; MaxBytes: LongInt): string;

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

function Koi8UPrefix(const Value: string; MaxBytes: LongInt): string;
var
  Count: LongInt;
begin
  if MaxBytes <= 0 then
    Exit('');
  Count := Length(Value);
  if Count > MaxBytes then
    Count := MaxBytes;
  Result := Copy(Value, 1, Count);
end;

function ViewLabel(const Value: string): string;
begin
  if Length(Value) <= 60 then
    Result := Value
  else
    Result := Koi8UPrefix(Value, 57) + '...';
end;

{ Шматок рядка до MaxBytes байт╕в. У KOI8-U байт це л╕тера, тому р╕зати
  можна на будь-як╕й меж╕; порожн╕й шматок неможливий - ╕накше цикл
  виклик╕в не зсунувся б з м╕сця. }
function NextKoi8UChunk(const Value: string; Start: LongInt;
  MaxBytes: LongInt; out Count: LongInt): string;
begin
  Count := Length(Value) - Start + 1;
  if Count > MaxBytes then
    Count := MaxBytes;
  if Count < 1 then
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
        Chunk := NextKoi8UChunk(Fact, ChunkLength + 1, 44, ChunkSize);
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
    Exit('Зв╕т: в╕дсутн╕й');
  if Evidence.ReportFresh then
    Prefix := 'св╕жий'
  else
    Prefix := 'застар╕в';
  Result := 'Зв╕т ' + Evidence.ReportId + ' / ' +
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
    Name := 'не обрано';
  Result := 'Проф╕ль: ' + Name + ' - ' +
    InstallerProfileStateText(Evidence.ProfileState);
end;

procedure AddEvidenceGroup(var View: TDialog; ListIndex: LongInt;
  const Category, Details, EmptyText: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Koi8UPrefix(Category, 47));
  AddDetailItems(View, ListIndex, Details, EmptyText);
end;

procedure AddMetadataValue(var View: TDialog; ListIndex: LongInt;
  const Caption, Value: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Koi8UPrefix(Caption, 47));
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
    ViewLabel('WSM - ╤нсталятор: ' + InstallerStepTitle(State.Current)));
  DlgLabel(View, 0, 10, ViewLabel(ReportCaption(State.Evidence)));
  DlgLabel(View, 0, 20, ViewLabel(ProfileCaption(State.Evidence)));

  { Один системний список; довг╕ значення розбиваються на рядки <=47 байт╕в. }
  ListIndex := DlgList(View, 0, 31, 360, 70);
  case State.Current of
    isHardware:
      begin
        AddEvidenceGroup(View, ListIndex, 'П╕дтверджено',
          State.Evidence.ConfirmedDetails, 'детал╕ не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлен╕');
        AddEvidenceGroup(View, ListIndex, 'Не оц╕нювалося',
          State.Evidence.NotAssessedDetails, 'детал╕ не передано');
        AddMetadataValue(View, ListIndex, '╤дентиф╕катор зв╕ту',
          State.Evidence.ReportId);
        AddMetadataValue(View, ListIndex, 'Верс╕я схеми зв╕ту',
          State.Evidence.ReportSchemaVersion);
      end;
    isProfile:
      begin
        AddEvidenceGroup(View, ListIndex, 'П╕дтверджено',
          State.Evidence.ConfirmedDetails, 'детал╕ не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлен╕');
        AddEvidenceGroup(View, ListIndex, 'Не оц╕нювалося',
          State.Evidence.NotAssessedDetails, 'детал╕ не передано');
        AddMetadataValue(View, ListIndex, 'В╕дбиток джерела проф╕лю',
          State.Evidence.ProfileSourceDigest);
        AddMetadataValue(View, ListIndex, 'З╕ставлення проф╕лю',
          State.Evidence.ProfileMatchDetails);
      end;
    isTarget:
      begin
        if State.Evidence.TargetIdentityCaptured then
          AddMetadataValue(View, ListIndex, '╤дентичн╕сть ц╕л╕',
            'заф╕ксована системою; повторну перев╕рку викону╓ система')
        else
          AddMetadataValue(View, ListIndex, '╤дентичн╕сть ц╕л╕',
            'не заф╕ксована');
        AddMetadataValue(View, ListIndex, 'З╕ставлення проф╕лю',
          State.Evidence.ProfileMatchDetails);
        AddEvidenceGroup(View, ListIndex, 'Не оц╕нювалося',
          State.Evidence.NotAssessedDetails, 'детал╕ не передано');
      end;
    isPartition:
      begin
        if State.Evidence.PlanPreviewAvailable then
          AddMetadataValue(View, ListIndex, 'Стан плану',
            'попередн╕й перегляд доступний')
        else
          AddMetadataValue(View, ListIndex, 'Стан плану',
            'план не сформовано');
        AddMetadataValue(View, ListIndex, 'В╕дбиток плану',
          State.Evidence.PlanDigest);
        AddEvidenceGroup(View, ListIndex, 'В╕дом╕ обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлен╕');
        AddEvidenceGroup(View, ListIndex, 'Не оц╕нювалося',
          State.Evidence.NotAssessedDetails, 'детал╕ не передано');
      end;
    isConsent:
      begin
        AddMetadataValue(View, ListIndex, 'В╕дбиток плану',
          State.Evidence.PlanDigest);
        if State.Evidence.ConsentStepIndex > 0 then
          ConsentIndexText := IntToStr(State.Evidence.ConsentStepIndex)
        else
          ConsentIndexText := 'не передано';
        ConsentPurpose := 'Крок згоди ' + ConsentIndexText + ': ' +
          State.Evidence.ConsentStepPurpose;
        AddMetadataValue(View, ListIndex, 'Призначення кроку згоди',
          ConsentPurpose);
        AddMetadataValue(View, ListIndex, 'В╕дбиток кроку згоди',
          State.Evidence.ConsentStepDigest);
      end;
    isSummary:
      begin
        AddEvidenceGroup(View, ListIndex, 'П╕дтверджено',
          State.Evidence.ConfirmedDetails, 'детал╕ не передано');
        AddEvidenceGroup(View, ListIndex, 'Обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлен╕');
        AddEvidenceGroup(View, ListIndex, 'Не оц╕нювалося',
          State.Evidence.NotAssessedDetails, 'детал╕ не передано');
        AddMetadataValue(View, ListIndex, 'В╕дбиток плану',
          State.Evidence.PlanDigest);
        AddMetadataValue(View, ListIndex, 'В╕дбиток кроку згоди',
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
  { Еталон кадру ╕нсталятора. Оновлено разом ╕з KOI8-U-кл╕тинкою екрана:
  до перекодування той самий кадр обр╕зав текст на п╕вслов╕ ("Зв╕т ...
  hwcheck-fixture-1 - ..."), бо ширина рядка м╕рялася байтами UTF-8.
  П╕сля переходу на KOI8-U рядки вкладаються ц╕лком ("... - с╕чний",
  "докази перев╕рено", "довгим текстом"). Зн╕мок кадру до ╕ п╕сля
  зв╕рено п╕ксельно: 476 байт╕в р╕зниц╕, ус╕ - в рядках тексту. }
  InstallerGoldenFrameFingerprint = 'DE67435C';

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
  Evidence.ProfileMatchDetails := 'один точний зб╕г';
  Evidence.PlanDigest := 'sha256:' + StringOfChar('a', 64);
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := 'Синтетичний опис кроку згоди з довгим текстом; останн╕й фрагмент укра╖нського тексту ма╓ лишитися видимим п╕сля перенесення рядк╕в';
  Evidence.ConsentStepDigest := 'sha256:' + StringOfChar('c', 64);
  Evidence.ConfirmedDetails := '╤нвентаризац╕я PCI: виявлено; тополог╕я USB: перел╕чено';
  Evidence.KnownLimitationsDetails := 'Прискорення граф╕ки: не перев╕рено';
  Evidence.NotAssessedDetails := 'призупинення та ауд╕о Wi-Fi';
  InstallerInit(State, Evidence);

  { Крок обладнання: зв╕т ╕ три категор╕╖ доказ╕в. }
  InstallerViewBuild(View, State);
  ViewExpect(View.Count > 0, Failures, 'системний д╕алог ма╓ м╕стити елементи');
  ViewExpect(DialogHasText(View, 'fixture-report-view-001'), Failures,
    '╕дентиф╕катор зв╕ту ма╓ бути видимим');
  ViewExpect(DialogHasText(View, 'fixture/vendor-model'), Failures,
    'обраний апаратний проф╕ль ма╓ бути видимим');
  ViewExpect(DialogListsContain(View, 'П╕дтверджено'), Failures,
    'категор╕я п╕дтверджених доказ╕в ма╓ бути видимою');
  ViewExpect(DialogListsContain(View, 'Обмеження'), Failures,
    'категор╕я обмежень ма╓ бути видимою');
  ViewExpect(DialogListsContain(View, 'Не оц╕нювалося'), Failures,
    'категор╕я неоц╕неного ма╓ бути видимою');

  { Крок проф╕лю: повний digest джерела та результат з╕ставлення. }
  State.Current := isProfile;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('b', 64)), Failures,
    'повний digest джерела проф╕лю ма╓ збер╕гатися у списку');
  ViewExpect(DialogListsContain(View, 'один точний зб╕г'), Failures,
    'детал╕ точного з╕ставлення проф╕лю мають бути видимими');

  { Крок розм╕тки: точний digest плану без обр╕зання. }
  State.Current := isPartition;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('a', 64)), Failures,
    'повний digest плану ма╓ збер╕гатися у списку');

  { Крок згоди: призначення та digest конкретного кроку. }
  State.Current := isConsent;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View,
    'останн╕й фрагмент укра╖нського тексту'),
    Failures, 'хв╕ст довгого призначення згоди ма╓ пережити перенесення рядк╕в');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('c', 64)), Failures,
    'повний digest кроку згоди ма╓ збер╕гатися у списку');

  ViewExpect(View.Count <= CtlMax, Failures,
    'д╕алог ма╓ вкладатися в системний л╕м╕т контрол╕в');
  ViewExpect(View.Focus >= 0, Failures,
    'фокус ма╓ бути встановлений на безпечну команду');
  SafeFocus := View.Focus;
  ViewExpect((View.Ctl[SafeFocus].Kind = ckButton) and
    (View.Ctl[SafeFocus].Cmd = InstallerViewCommandCode(icCancel)), Failures,
    'початковий фокус ма╓ бути на "Скасувати"');

  ViewExpect(InstallerViewKey(View, kTab, 0), Failures,
    'Tab ма╓ оброблятися системним набором контрол╕в');
  ViewExpect(View.Focus <> SafeFocus, Failures,
    'Tab ма╓ перем╕стити фокус до ╕ншого системного контролу');
  ViewExpect(InstallerViewKey(View, kTab, modShift), Failures,
    'Shift+Tab ма╓ оброблятися системним набором контрол╕в');
  ViewExpect(View.Focus = SafeFocus, Failures,
    'Shift+Tab ма╓ повернути фокус до "Скасувати"');

  ViewExpect(InstallerViewClick(View, 5, 52), Failures,
    'клацання списку ма╓ оброблятися через vy_ctrl');
  ViewExpect((View.Focus >= 0) and (View.Ctl[View.Focus].Kind = ckList),
    Failures, 'клацання списку ма╓ передати йому фокус');
  InitialSelection := View.Ctl[View.Focus].Sel;

  ViewExpect(InstallerViewKey(View, kDown, 0), Failures,
    'стр╕лка вниз ма╓ обробляти виб╕р у списку');
  if View.Focus >= 0 then
    ViewExpect(View.Ctl[View.Focus].Sel <> InitialSelection, Failures,
      'стр╕лка вниз ма╓ зм╕нити вибраний рядок');

  NextButton := -1;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckButton) and
       (View.Ctl[I].Cmd = InstallerViewCommandCode(icNext)) then
      NextButton := I;
  ViewExpect(NextButton >= 0, Failures,
    'доступна д╕я "Дал╕" ма╓ бути системною кнопкою');
  if NextButton >= 0 then
  begin
    View.Focus := NextButton;
    ViewExpect(InstallerViewKey(View, kEnter, 0), Failures,
      'Enter ма╓ активувати сфокусовану системну команду');
    ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icNext), Failures,
      'Enter ма╓ повернути системний ╕дентиф╕катор команди "Дал╕"');
  end;
  ViewExpect(InstallerViewKey(View, kEsc, 0), Failures,
    'Esc ма╓ викликати команду скасування системного д╕алогу');
  ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icCancel), Failures,
    'Esc ма╓ повертати той самий ╕дентиф╕катор, що й меню "Скасувати"');

  { Повний кадр ╕ в╕дс╕чене перемалювання мають зб╕гатися поб╕тово. }
  FrameInit(FullFrame, 380, 260);
  InstallerViewPaint(FullFrame, 4, 4, View, True);
  FrameFingerprint := FrameFingerprintOf(FullFrame);
  ViewExpect(FrameFingerprint = InstallerGoldenFrameFingerprint, Failures,
    'кадр ╕нсталятора ма╓ зб╕гатися з еталоном ' + InstallerGoldenFrameFingerprint +
    '; отримано ' + FrameFingerprint);

  FrameInit(PartialFrame, 380, 260);
  PartialFrame.ClipOn := True;
  RgnClear(PartialFrame.Clip);
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 0, 380, 194));
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 200, 380, 260));
  InstallerViewPaint(PartialFrame, 4, 4, View, True);
  PartialFingerprint := FrameFingerprintOf(PartialFrame);
  ViewExpect(PartialFingerprint = FrameFingerprint, Failures,
    'часткове перемалювання ма╓ давати той самий кадр, що й повне');

  HasInk := False;
  for I := 0 to High(FullFrame.Bits) do
    if FullFrame.Bits[I] <> 0 then
    begin
      HasInk := True;
      Break;
    end;
  ViewExpect(HasInk, Failures,
    'системне малювання vy_ctrl ма╓ створювати непорожн╕й кадр');

  Result := Failures = '';
end;

end.
