{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подання інсталятора поверх системних контролів Вишні.

  Цей unit працює з TDialog, який належить системному шару. Він не створює
  top-level window, menu, framebuffer, event queue або event loop. Система
  викликає Build/Paint/Key/Click у межах власного lifecycle; малювання й
  маршрутизація вводу делегуються vy_ctrl безпосередньо.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit vy_install_view;

interface

uses
  vy_wm_types,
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
function InstallerViewSelfTest(var Failures, FrameFingerprint: string): Boolean;

{ Обрізає рядок до MaxBytes байтів, не розриваючи UTF-8-літеру. Внутрішній
  текст - UTF-8, тому байтова межа НЕ збігається з межею літери: «Вікно» -
  це 10 байтів, і обрізок на 5 байтах лишив би половину «к». Раніше тут
  стояла KOI8-U-арифметика (байт = літера) під назвою Koi8UPrefix.
  Винесено в interface, бо це єдина частина візуальної частини
  інсталятора, яку можна перевірити без кадру. }
function Utf8Prefix(const Value: string; MaxBytes: LongInt): string;

implementation

uses
  vy_os,
  vy_events,
  vy_region,
  vy_text;

function InstallerViewCommandCode(Command: TInstallerCommand): LongInt;
begin
  InstallerViewCommandCode := InstallerViewCommandBase + Ord(Command);
end;

function Utf8Prefix(const Value: string; MaxBytes: LongInt): string;
begin
  if MaxBytes <= 0 then
    Exit('');
  Utf8Prefix := Utf8SafeTruncate(Value, MaxBytes);
end;

function ViewLabel(const Value: string): string;
begin
  { Бюджет у байтах подвоєно разом із переходом на UTF-8: 120 байтів - це
    ті самі ~60 літер, що й 60 байтів у KOI8-U. Інакше підпис обрізався б
    удвічі раніше й показував "... - с..." замість "... - січний". }
  if Length(Value) <= 120 then
    ViewLabel := Value
  else
    ViewLabel := Utf8Prefix(Value, 114) + '...';
end;

{ Шматок рядка до MaxBytes байтів, що НЕ рве UTF-8-літеру. Раніше тут
  стояла KOI8-U-арифметика (байт = літера), і в UTF-8 шматок на 44 байти
  лишав у рядку половину літери. Порожній шматок неможливий - інакше цикл
  викликів не зсунувся б з місця, тому беремо хоча б одну літеру. }
function NextUtf8Chunk(const Value: string; Start: LongInt;
  MaxBytes: LongInt; var Count: LongInt): string;
begin
  NextUtf8Chunk := Utf8SafeTruncate(Copy(Value, Start, Length(Value) - Start + 1),
    MaxBytes);
  Count := Length(NextUtf8Chunk);
  if Count < 1 then
  begin
    Count := 1;
    NextUtf8Chunk := Copy(Value, Start, 1);
  end;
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
    Fact := OsTrim(Copy(Details, Start, Finish - Start));
    if Fact <> '' then
    begin
      ChunkLength := 0;
      while (ChunkLength < Length(Fact)) and
            (View.Ctl[ListIndex].ItemCount < ListMax) do
      begin
        Chunk := NextUtf8Chunk(Fact, ChunkLength + 1, 88, ChunkSize);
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
  ReportCaption := 'Звіт ' + Evidence.ReportId + ' / ' +
    Evidence.ReportSchemaVersion + ' - ' + Prefix;
end;

function ProfileCaption(const Evidence: TInstallerEvidence): string;
var
  Name: string;
begin
  { Короткий стабільний ідентифікатор профілю має бути видимим першим;
    стан валідації не повинен витісняти його обрізанням підпису. }
  Name := OsTrim(Evidence.ProfileSlug);
  if Name = '' then
    Name := OsTrim(Evidence.ProfileVendor + ' ' + Evidence.ProfileModel);
  if Name = '' then
    Name := 'не обрано';
  ProfileCaption := 'Профіль: ' + Name + ' - ' +
    InstallerProfileStateText(Evidence.ProfileState);
end;

procedure AddEvidenceGroup(var View: TDialog; ListIndex: LongInt;
  const Category, Details, EmptyText: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Utf8Prefix(Category, 95));
  AddDetailItems(View, ListIndex, Details, EmptyText);
end;

procedure AddMetadataValue(var View: TDialog; ListIndex: LongInt;
  const Caption, Value: string);
begin
  if View.Ctl[ListIndex].ItemCount >= ListMax then
    Exit;
  DlgListAdd(View, ListIndex, Utf8Prefix(Caption, 95));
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
    ViewLabel('WSM - Інсталятор: ' + InstallerStepTitle(State.Current)));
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
        AddMetadataValue(View, ListIndex, 'Відбиток джерела профілю',
          State.Evidence.ProfileSourceDigest);
        AddMetadataValue(View, ListIndex, 'Зіставлення профілю',
          State.Evidence.ProfileMatchDetails);
      end;
    isTarget:
      begin
        if State.Evidence.TargetIdentityCaptured then
          AddMetadataValue(View, ListIndex, 'Ідентичність цілі',
            'зафіксована системою; повторну перевірку виконує система')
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
        AddMetadataValue(View, ListIndex, 'Відбиток плану',
          State.Evidence.PlanDigest);
        AddEvidenceGroup(View, ListIndex, 'Відомі обмеження',
          State.Evidence.KnownLimitationsDetails, 'не встановлені');
        AddEvidenceGroup(View, ListIndex, 'Не оцінювалося',
          State.Evidence.NotAssessedDetails, 'деталі не передано');
      end;
    isConsent:
      begin
        AddMetadataValue(View, ListIndex, 'Відбиток плану',
          State.Evidence.PlanDigest);
        if State.Evidence.ConsentStepIndex > 0 then
          ConsentIndexText := OsIntToStr(State.Evidence.ConsentStepIndex)
        else
          ConsentIndexText := 'не передано';
        ConsentPurpose := 'Крок згоди ' + ConsentIndexText + ': ' +
          State.Evidence.ConsentStepPurpose;
        AddMetadataValue(View, ListIndex, 'Призначення кроку згоди',
          ConsentPurpose);
        AddMetadataValue(View, ListIndex, 'Відбиток кроку згоди',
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
        AddMetadataValue(View, ListIndex, 'Відбиток плану',
          State.Evidence.PlanDigest);
        AddMetadataValue(View, ListIndex, 'Відбиток кроку згоди',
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

  { Безпечний фокус: "Скасувати", а на останньому кроці - "Назад". }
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
  InstallerViewKey := DlgKey(View, Key, Mods);
end;

function InstallerViewClick(var View: TDialog; X, Y: LongInt): Boolean;
begin
  { X/Y відносні до початку вмісту, як визначено системним vy_ctrl. }
  InstallerViewClick := DlgClick(View, X, Y);
end;

const
  { Еталон кадру інсталятора. Оновлено вдруге - тепер під UTF-8.

  Історія: спершу кадр міряв ширину байтами UTF-8 і рвав текст на півслові;
  потім дерево перекодували в KOI8-U, де байт = літера, і рядки вкладалися
  цілком (DE67435C). Після переходу дерева назад на UTF-8 байтові бюджети
  знову стали вдвічі тіснішими за літери: "Звіт ... - свіжий" різався до
  "... - свіж", список доказів рвався посеред слова, а підпис режиму
  обривався на півлітері.

  Тому бюджети піднято до колишньої місткості в ЛІТЕРАХ (Text 63->127,
  Items 47->95, підпис 60->120 байтів, шматок деталей 44->88) і обрізка
  скрізь іде через Utf8SafeTruncate. Кадр звірено піксельно: підписи
  "Звіт ... - свіжий", "Профіль ... - докази перевірено", рядки доказів
  "Інвентаризація PCI: виявлено" / "топологія USB: перелічено" видно
  цілком, півлітер немає. }
  InstallerGoldenFrameFingerprint = '7B1A6680';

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
  FrameFingerprintOf := OsIntToHex(LongInt(Hash), 8);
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
  DialogHasText := False;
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
        Joined := Joined + OsTrim(View.Ctl[I].Items[J]);
  DialogListsContain := Pos(Needle, Joined) > 0;
end;

function InstallerViewSelfTest(var Failures, FrameFingerprint: string): Boolean;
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
  Evidence.ProfileMatchDetails := 'один точний збіг';
  Evidence.PlanDigest := 'sha256:' + StringOfChar('a', 64);
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := 'Синтетичний опис кроку згоди з довгим текстом; останній фрагмент українського тексту має лишитися видимим після перенесення рядків';
  Evidence.ConsentStepDigest := 'sha256:' + StringOfChar('c', 64);
  Evidence.ConfirmedDetails := 'Інвентаризація PCI: виявлено; топологія USB: перелічено';
  Evidence.KnownLimitationsDetails := 'Прискорення графіки: не перевірено';
  Evidence.NotAssessedDetails := 'призупинення та аудіо Wi-Fi';
  InstallerInit(State, Evidence);

  { Крок обладнання: звіт і три категорії доказів. }
  InstallerViewBuild(View, State);
  ViewExpect(View.Count > 0, Failures, 'системний діалог має містити елементи');
  ViewExpect(DialogHasText(View, 'fixture-report-view-001'), Failures,
    'ідентифікатор звіту має бути видимим');
  ViewExpect(DialogHasText(View, 'fixture/vendor-model'), Failures,
    'обраний апаратний профіль має бути видимим');
  ViewExpect(DialogListsContain(View, 'Підтверджено'), Failures,
    'категорія підтверджених доказів має бути видимою');
  ViewExpect(DialogListsContain(View, 'Обмеження'), Failures,
    'категорія обмежень має бути видимою');
  ViewExpect(DialogListsContain(View, 'Не оцінювалося'), Failures,
    'категорія неоціненого має бути видимою');

  { Крок профілю: повний digest джерела та результат зіставлення. }
  State.Current := isProfile;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('b', 64)), Failures,
    'повний digest джерела профілю має зберігатися у списку');
  ViewExpect(DialogListsContain(View, 'один точний збіг'), Failures,
    'деталі точного зіставлення профілю мають бути видимими');

  { Крок розмітки: точний digest плану без обрізання. }
  State.Current := isPartition;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('a', 64)), Failures,
    'повний digest плану має зберігатися у списку');

  { Крок згоди: призначення та digest конкретного кроку. }
  State.Current := isConsent;
  InstallerViewBuild(View, State);
  ViewExpect(DialogListsContain(View,
    'останній фрагмент українського тексту'),
    Failures, 'хвіст довгого призначення згоди має пережити перенесення рядків');
  ViewExpect(DialogListsContain(View, 'sha256:' + StringOfChar('c', 64)), Failures,
    'повний digest кроку згоди має зберігатися у списку');

  ViewExpect(View.Count <= CtlMax, Failures,
    'діалог має вкладатися в системний ліміт контролів');
  ViewExpect(View.Focus >= 0, Failures,
    'фокус має бути встановлений на безпечну команду');
  SafeFocus := View.Focus;
  ViewExpect((View.Ctl[SafeFocus].Kind = ckButton) and
    (View.Ctl[SafeFocus].Cmd = InstallerViewCommandCode(icCancel)), Failures,
    'початковий фокус має бути на "Скасувати"');

  ViewExpect(InstallerViewKey(View, kTab, 0), Failures,
    'Tab має оброблятися системним набором контролів');
  ViewExpect(View.Focus <> SafeFocus, Failures,
    'Tab має перемістити фокус до іншого системного контролу');
  ViewExpect(InstallerViewKey(View, kTab, modShift), Failures,
    'Shift+Tab має оброблятися системним набором контролів');
  ViewExpect(View.Focus = SafeFocus, Failures,
    'Shift+Tab має повернути фокус до "Скасувати"');

  ViewExpect(InstallerViewClick(View, 5, 52), Failures,
    'клацання списку має оброблятися через vy_ctrl');
  ViewExpect((View.Focus >= 0) and (View.Ctl[View.Focus].Kind = ckList),
    Failures, 'клацання списку має передати йому фокус');
  InitialSelection := View.Ctl[View.Focus].Sel;

  ViewExpect(InstallerViewKey(View, kDown, 0), Failures,
    'стрілка вниз має обробляти вибір у списку');
  if View.Focus >= 0 then
    ViewExpect(View.Ctl[View.Focus].Sel <> InitialSelection, Failures,
      'стрілка вниз має змінити вибраний рядок');

  NextButton := -1;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckButton) and
       (View.Ctl[I].Cmd = InstallerViewCommandCode(icNext)) then
      NextButton := I;
  ViewExpect(NextButton >= 0, Failures,
    'доступна дія "Далі" має бути системною кнопкою');
  if NextButton >= 0 then
  begin
    View.Focus := NextButton;
    ViewExpect(InstallerViewKey(View, kEnter, 0), Failures,
      'Enter має активувати сфокусовану системну команду');
    ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icNext), Failures,
      'Enter має повернути системний ідентифікатор команди "Далі"');
  end;
  ViewExpect(InstallerViewKey(View, kEsc, 0), Failures,
    'Esc має викликати команду скасування системного діалогу');
  ViewExpect(DlgTakeResult(View) = InstallerViewCommandCode(icCancel), Failures,
    'Esc має повертати той самий ідентифікатор, що й меню "Скасувати"');

  { Повний кадр і відсічене перемалювання мають збігатися побітово. }
  FrameInit(FullFrame, 380, 260);
  InstallerViewPaint(FullFrame, 4, 4, View, True);
  FrameFingerprint := FrameFingerprintOf(FullFrame);
  ViewExpect(FrameFingerprint = InstallerGoldenFrameFingerprint, Failures,
    'кадр інсталятора має збігатися з еталоном ' + InstallerGoldenFrameFingerprint +
    '; отримано ' + FrameFingerprint);

  FrameInit(PartialFrame, 380, 260);
  PartialFrame.ClipOn := True;
  RgnClear(PartialFrame.Clip);
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 0, 380, 194));
  RgnAddRect(PartialFrame.Clip, MakeRect(0, 200, 380, 260));
  InstallerViewPaint(PartialFrame, 4, 4, View, True);
  PartialFingerprint := FrameFingerprintOf(PartialFrame);
  ViewExpect(PartialFingerprint = FrameFingerprint, Failures,
    'часткове перемалювання має давати той самий кадр, що й повне');

  HasInk := False;
  for I := 0 to High(FullFrame.Bits) do
    if FullFrame.Bits[I] <> 0 then
    begin
      HasInk := True;
      Break;
    end;
  ViewExpect(HasInk, Failures,
    'системне малювання vy_ctrl має створювати непорожній кадр');

  InstallerViewSelfTest := Failures = '';
end;

end.
