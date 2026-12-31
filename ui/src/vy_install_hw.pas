{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Джерело даних про обладнання для інсталятора.

  Модель окремо від джерела, як TFs у Командері: запис
  THwProvider із процедурою-зчитувачем і конкретні реалізації. Інсталятор не читає файлів,
  не запускає wsm-hwcheck і не парсить JSON - він бере готовий
  знімок (THwSnapshot) і показує його.

  Достовірність звіту й профілю вирішує Python (wsm_install:
  profile.py, disk_identity.py). Тут лише те, що вже вирішено,
  подане як дані.

  ADR 0017. }

unit vy_install_hw;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils;

type
  { Один диск у знімку. Нічого не обчислюється - усе приходить
    від системи вже перевіреним. }
  THwDisk = record
    Name: string;          { /dev/sda, /dev/nvme0n1 }
    SizeBytes: Int64;
    Model: string;
    Removable: Boolean;
    IdentityEvaluated: Boolean; { False означає "не оцінено", а не mismatch/pass }
    IdentityMatched: Boolean;  { чи збігся з ідентифікацією профілю }
    HoldsKnown: Boolean;       { чи вдалося визначити, який диск тримає працюючу систему }
    HoldsRunning: Boolean;     { диск тримає систему, з якої ми працюємо; ціллю бути не може }
  end;

  THwDiskArray = array of THwDisk;
  THwTextArray = array of string;

  { Стан звіту wsm-hwcheck. }
  THwReportState = (
    hrsMissing,    { звіту немає }
    hrsStale,      { звіт є, але застарілий }
    hrsFresh       { звіт є і свіжий }
  );

  { Знімок обладнання. Це ВСЕ, що інсталятор знає про залізо. }
  THwSnapshot = record
    Report: THwReportState;
    ReportId: string;
    SchemaVersion: string;
    ReportSource: string;       { provenance report, already normalized by host }
    CpuModel: string;
    MemoryMiB: LongInt;
    Firmware: string;      { uefi / bios }
    Disks: THwDiskArray;
    SelectedDiskIndex: LongInt; { -1: ціль ще не обрано }
    { Профіль: порожній Slug означає "не обрано". }
    ProfileSlug: string;
    ProfileEvidenceSource: string; { provenance evidence bundle }
    ProfileHasEvidence: Boolean;
    ProfileMatchesReport: Boolean;
    { Обмеження, відомі з профілю. Показуються як є. }
    KnownLimitations: THwTextArray;
    { Що не оцінювалося взагалі. }
    NotAssessed: THwTextArray;
  end;

  { Джерело знімка - запис із процедурою-зчитувачем, а не клас (ADR 0043):
    Кісточка не вміє VMT, а інсталятору потрібен лише один виклик.
    Порожній ReadSnapshot - це «джерела немає»: інсталятор показує
    чесний стан «звіт відсутній». }
  THwProviderContext = record
    StaticSnapshot: THwSnapshot;
    Root: string;
  end;

  THwSnapshotProc = function(var Context: THwProviderContext): THwSnapshot;

  THwProvider = record
    Context: THwProviderContext;
    ReadSnapshot: THwSnapshotProc;
  end;

{ Джерело з готовим знімком: для тестів і для системи, яка вже
  все зібрала. }
procedure HwProviderInitStatic(var Provider: THwProvider; const A: THwSnapshot);

{ Знімок від джерела; без джерела - порожній знімок із чесним станом. }
function HwProviderSnapshot(var Provider: THwProvider): THwSnapshot;

{ Синтетичні машини для перевірок. Кожна - окремий випадок, який
  інсталятор мусить обробити правильно. }
function SyntheticVerified: THwSnapshot;      { є свіжий звіт і профіль із доказами }
function SyntheticNoProfile: THwSnapshot;     { є звіт, профілю немає }
function SyntheticNoReport: THwSnapshot;
function SyntheticIdentityMismatch: THwSnapshot; { диск не збігається з ідентифікацією }

{ Чи можна взагалі рухатися далі кроку "Обладнання". }
const
  { Позначка джерела чернетки: вікно за нею показує повний перелік. }
  HwDraftSource = 'чернетка з цієї машини';

{ Чернетка профілю з того, що видно тут і зараз. Доказів вона не має й не вдає:
  ProfileHasEvidence = False, тож установлення лишається заблокованим. }
procedure HwDraftProfile(var A: THwSnapshot);

function HwAllowsProfile(const A: THwSnapshot): Boolean;

{ Людська причина, чому не можна. Порожній рядок - можна. }
function HwBlockReason(const A: THwSnapshot): string;

{ Скільки дисків придатні як ціль. }
function HwUsableDiskCount(const A: THwSnapshot): LongInt;
function HwSelectedDiskAvailable(const A: THwSnapshot): Boolean;

implementation

function HwStaticSnapshot(var Context: THwProviderContext): THwSnapshot;
begin
  HwStaticSnapshot := Context.StaticSnapshot;
end;

procedure HwProviderInitStatic(var Provider: THwProvider; const A: THwSnapshot);
begin
  Provider.Context.StaticSnapshot := A;
  Provider.Context.Root := '';
  Provider.ReadSnapshot := @HwStaticSnapshot;
end;

function HwProviderSnapshot(var Provider: THwProvider): THwSnapshot;
begin
  if Provider.ReadSnapshot = nil then
  begin
    { Те саме, що раніше робив викликач для nil-провайдера: порожній знімок
      із чесним станом «звіту немає», а не падіння. }
    HwProviderSnapshot := Default(THwSnapshot);
    HwProviderSnapshot.Report := hrsMissing;
    HwProviderSnapshot.SelectedDiskIndex := -1;
    Exit;
  end;
  HwProviderSnapshot := Provider.ReadSnapshot(Provider.Context);
end;

function SyntheticVerified: THwSnapshot;
begin
  SyntheticVerified.Report := hrsFresh;
  SyntheticVerified.ReportId := 'synthetic-report-verified';
  SyntheticVerified.SchemaVersion := '1';
  SyntheticVerified.ReportSource := 'synthetic: wsm-hwcheck';
  SyntheticVerified.CpuModel := 'Synthetic x86-64';
  SyntheticVerified.MemoryMiB := 8192;
  SyntheticVerified.Firmware := 'uefi';
  SetLength(SyntheticVerified.Disks, 1);
  SyntheticVerified.Disks[0].Name := '/dev/sda';
  SyntheticVerified.Disks[0].SizeBytes := 137438953472;
  SyntheticVerified.Disks[0].Model := 'Synthetic SSD';
  SyntheticVerified.Disks[0].Removable := False;
  SyntheticVerified.Disks[0].IdentityEvaluated := True;
  SyntheticVerified.Disks[0].IdentityMatched := True;
  SyntheticVerified.SelectedDiskIndex := 0;
  SyntheticVerified.ProfileSlug := 'synthetic/verified';
  SyntheticVerified.ProfileEvidenceSource := 'synthetic: evidence.json';
  SyntheticVerified.ProfileHasEvidence := True;
  SyntheticVerified.ProfileMatchesReport := True;
  SyntheticVerified.KnownLimitations := nil;
  SyntheticVerified.NotAssessed := nil;
end;

function SyntheticNoProfile: THwSnapshot;
begin
  SyntheticNoProfile := SyntheticVerified;
  SyntheticNoProfile.SelectedDiskIndex := -1;
  SyntheticNoProfile.ProfileSlug := '';
  SyntheticNoProfile.ProfileEvidenceSource := '';
  SyntheticNoProfile.ProfileHasEvidence := False;
  SyntheticNoProfile.ProfileMatchesReport := False;
end;

function SyntheticNoReport: THwSnapshot;
begin
  SyntheticNoReport := SyntheticVerified;
  SyntheticNoReport.SelectedDiskIndex := -1;

  { Без wsm-hwcheck немає авторитетного inventory snapshot.
    Невідомі CPU/RAM/firmware/disks - "не оцінено", а не успішна інвентаризація. }
  SyntheticNoReport.Report := hrsMissing;
  SyntheticNoReport.ReportId := '';
  SyntheticNoReport.SchemaVersion := '';
  SyntheticNoReport.ReportSource := '';
  SyntheticNoReport.CpuModel := '';
  SyntheticNoReport.MemoryMiB := 0;
  SyntheticNoReport.Firmware := '';
  SetLength(SyntheticNoReport.Disks, 0);

  SyntheticNoReport.ProfileSlug := '';
  SyntheticNoReport.ProfileEvidenceSource := '';
  SyntheticNoReport.ProfileHasEvidence := False;
  SyntheticNoReport.ProfileMatchesReport := False;
  SyntheticNoReport.KnownLimitations := nil;
  SyntheticNoReport.NotAssessed := nil;
end;

function SyntheticIdentityMismatch: THwSnapshot;
begin
  SyntheticIdentityMismatch := SyntheticVerified;
  SyntheticIdentityMismatch.Disks[0].IdentityMatched := False;
  SyntheticIdentityMismatch.KnownLimitations := nil;
  SetLength(SyntheticIdentityMismatch.KnownLimitations, 1);
  SyntheticIdentityMismatch.KnownLimitations[0] := 'Ідентичність диска не збігається з профілем';
end;

function HwAllowsProfile(const A: THwSnapshot): Boolean;
begin
  HwAllowsProfile := (A.Report = hrsFresh) and (A.ReportId <> '');
end;

function HwBlockReason(const A: THwSnapshot): string;
begin
  HwBlockReason := '';
  case A.Report of
    hrsMissing:
      HwBlockReason := 'Звіту wsm-hwcheck немає - обладнання не оцінено.';
    hrsStale:
      HwBlockReason := 'Звіт wsm-hwcheck застарілий - потрібен новий.';
    hrsFresh:
      if A.ReportId = '' then
        HwBlockReason := 'Звіт без ідентифікатора - прийняти не можна.';
  end;
end;

function HwUsableDiskCount(const A: THwSnapshot): LongInt;
var
  i: LongInt;
begin
  HwUsableDiskCount := 0;
  for i := 0 to High(A.Disks) do
    if A.Disks[i].IdentityEvaluated and A.Disks[i].IdentityMatched
      and (not A.Disks[i].Removable) then
      Inc(HwUsableDiskCount);
end;

function HwSelectedDiskAvailable(const A: THwSnapshot): Boolean;
begin
  HwSelectedDiskAvailable := (A.SelectedDiskIndex >= 0)
    and (A.SelectedDiskIndex <= High(A.Disks));
  if not HwSelectedDiskAvailable then
    Exit;
  HwSelectedDiskAvailable := A.Disks[A.SelectedDiskIndex].IdentityEvaluated
    and A.Disks[A.SelectedDiskIndex].IdentityMatched
    and (not A.Disks[A.SelectedDiskIndex].Removable);
end;

procedure HwDraftProfile(var A: THwSnapshot);
var
  I, J: LongInt;
  Slug: string;

  procedure Note(const Line: string);
  begin
    SetLength(A.NotAssessed, Length(A.NotAssessed) + 1);
    A.NotAssessed[High(A.NotAssessed)] := Line;
  end;

begin
  if A.ProfileSlug <> '' then
    Exit;                        { готовий профіль не підміняємо }
  Slug := '';
  for J := 1 to Length(A.CpuModel) do
    case A.CpuModel[J] of
      'a'..'z', '0'..'9': Slug := Slug + A.CpuModel[J];
      'A'..'Z': Slug := Slug + Chr(Ord(A.CpuModel[J]) + 32);
    end;
  if Slug = '' then
    Slug := 'pc';
  A.ProfileSlug := 'chernetka/' + Slug;
  A.ProfileEvidenceSource := HwDraftSource;
  A.ProfileHasEvidence := False;
  A.ProfileMatchesReport := False;
  Note('процесор ' + A.CpuModel);
  Note('пам''ять ' + IntToStr(A.MemoryMiB) + ' МіБ');
  for I := 0 to High(A.Disks) do
    Note('диск ' + A.Disks[I].Name + ', ' + IntToStr(A.Disks[I].SizeBytes shr 30) + ' ГіБ');
  SetLength(A.KnownLimitations, Length(A.KnownLimitations) + 1);
  A.KnownLimitations[High(A.KnownLimitations)] :=
    'Чернетка: жодну функцію на цій машині не перевірено';
end;

end.
