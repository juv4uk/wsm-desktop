{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Джерело даних про обладнання для ╕нсталятора.

  Модель окремо в╕д джерела, як TFs у Командер╕: абстрактний
  THwProvider ╕ конкретн╕ реал╕зац╕╖. ╤нсталятор не чита╓ файл╕в,
  не запуска╓ wsm-hwcheck ╕ не парсить JSON - в╕н бере готовий
  зн╕мок (THwSnapshot) ╕ показу╓ його.

  Достов╕рн╕сть зв╕ту й проф╕лю вир╕шу╓ Python (wsm_install:
  profile.py, disk_identity.py). Тут лише те, що вже вир╕шено,
  подане як дан╕.

  ADR 0017. }

unit vy_install_hw;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  { Один диск у зн╕мку. Н╕чого не обчислю╓ться - усе приходить
    в╕д системи вже перев╕реним. }
  THwDisk = record
    Name: string;          { /dev/sda, /dev/nvme0n1 }
    SizeBytes: Int64;
    Model: string;
    Removable: Boolean;
    IdentityEvaluated: Boolean; { False означа╓ "не оц╕нено", а не mismatch/pass }
    IdentityMatched: Boolean;  { чи зб╕гся з ╕дентиф╕кац╕╓ю проф╕лю }
    HoldsKnown: Boolean;       { чи вдалося визначити, який диск трима╓ працюючу систему }
    HoldsRunning: Boolean;     { диск трима╓ систему, з яко╖ ми працю╓мо; ц╕ллю бути не може }
  end;

  THwDiskArray = array of THwDisk;
  THwTextArray = array of string;

  { Стан зв╕ту wsm-hwcheck. }
  THwReportState = (
    hrsMissing,    { зв╕ту нема╓ }
    hrsStale,      { зв╕т ╓, але застар╕лий }
    hrsFresh       { зв╕т ╓ ╕ св╕жий }
  );

  { Зн╕мок обладнання. Це ВСЕ, що ╕нсталятор зна╓ про зал╕зо. }
  THwSnapshot = record
    Report: THwReportState;
    ReportId: string;
    SchemaVersion: string;
    ReportSource: string;       { provenance report, already normalized by host }
    CpuModel: string;
    MemoryMiB: LongInt;
    Firmware: string;      { uefi / bios }
    Disks: THwDiskArray;
    SelectedDiskIndex: LongInt; { -1: ц╕ль ще не обрано }
    { Проф╕ль: порожн╕й Slug означа╓ "не обрано". }
    ProfileSlug: string;
    ProfileEvidenceSource: string; { provenance evidence bundle }
    ProfileHasEvidence: Boolean;
    ProfileMatchesReport: Boolean;
    { Обмеження, в╕дом╕ з проф╕лю. Показуються як ╓. }
    KnownLimitations: THwTextArray;
    { Що не оц╕нювалося взагал╕. }
    NotAssessed: THwTextArray;
  end;

  { Абстрактне джерело зн╕мка. }
  THwProvider = class
  public
    function Snapshot: THwSnapshot; virtual; abstract;
  end;

  { Джерело з готовим зн╕мком: для тест╕в ╕ для системи, яка вже
    все з╕брала. }
  TStaticHwProvider = class(THwProvider)
  private
    FSnapshot: THwSnapshot;
  public
    constructor Create(const A: THwSnapshot);
    function Snapshot: THwSnapshot; override;
  end;

{ Синтетичн╕ машини для перев╕рок. Кожна - окремий випадок, який
  ╕нсталятор мусить обробити правильно. }
function SyntheticVerified: THwSnapshot;      { ╓ св╕жий зв╕т ╕ проф╕ль ╕з доказами }
function SyntheticNoProfile: THwSnapshot;     { ╓ зв╕т, проф╕лю нема╓ }
function SyntheticNoReport: THwSnapshot;
function SyntheticIdentityMismatch: THwSnapshot; { диск не зб╕га╓ться з ╕дентиф╕кац╕╓ю }

{ Чи можна взагал╕ рухатися дал╕ кроку "Обладнання". }
function HwAllowsProfile(const A: THwSnapshot): Boolean;

{ Людська причина, чому не можна. Порожн╕й рядок - можна. }
function HwBlockReason(const A: THwSnapshot): string;

{ Ск╕льки диск╕в придатн╕ як ц╕ль. }
function HwUsableDiskCount(const A: THwSnapshot): LongInt;
function HwSelectedDiskAvailable(const A: THwSnapshot): Boolean;

implementation

constructor TStaticHwProvider.Create(const A: THwSnapshot);
begin
  inherited Create;
  FSnapshot := A;
end;

function TStaticHwProvider.Snapshot: THwSnapshot;
begin
  Result := FSnapshot;
end;

function SyntheticVerified: THwSnapshot;
begin
  Result.Report := hrsFresh;
  Result.ReportId := 'synthetic-report-verified';
  Result.SchemaVersion := '1';
  Result.ReportSource := 'synthetic: wsm-hwcheck';
  Result.CpuModel := 'Synthetic x86-64';
  Result.MemoryMiB := 8192;
  Result.Firmware := 'uefi';
  SetLength(Result.Disks, 1);
  Result.Disks[0].Name := '/dev/sda';
  Result.Disks[0].SizeBytes := 137438953472;
  Result.Disks[0].Model := 'Synthetic SSD';
  Result.Disks[0].Removable := False;
  Result.Disks[0].IdentityEvaluated := True;
  Result.Disks[0].IdentityMatched := True;
  Result.SelectedDiskIndex := 0;
  Result.ProfileSlug := 'synthetic/verified';
  Result.ProfileEvidenceSource := 'synthetic: evidence.json';
  Result.ProfileHasEvidence := True;
  Result.ProfileMatchesReport := True;
  Result.KnownLimitations := nil;
  Result.NotAssessed := nil;
end;

function SyntheticNoProfile: THwSnapshot;
begin
  Result := SyntheticVerified;
  Result.SelectedDiskIndex := -1;
  Result.ProfileSlug := '';
  Result.ProfileEvidenceSource := '';
  Result.ProfileHasEvidence := False;
  Result.ProfileMatchesReport := False;
end;

function SyntheticNoReport: THwSnapshot;
begin
  Result := SyntheticVerified;
  Result.SelectedDiskIndex := -1;

  { Без wsm-hwcheck нема╓ авторитетного inventory snapshot.
    Нев╕дом╕ CPU/RAM/firmware/disks - "не оц╕нено", а не усп╕шна ╕нвентаризац╕я. }
  Result.Report := hrsMissing;
  Result.ReportId := '';
  Result.SchemaVersion := '';
  Result.ReportSource := '';
  Result.CpuModel := '';
  Result.MemoryMiB := 0;
  Result.Firmware := '';
  SetLength(Result.Disks, 0);

  Result.ProfileSlug := '';
  Result.ProfileEvidenceSource := '';
  Result.ProfileHasEvidence := False;
  Result.ProfileMatchesReport := False;
  Result.KnownLimitations := nil;
  Result.NotAssessed := nil;
end;

function SyntheticIdentityMismatch: THwSnapshot;
begin
  Result := SyntheticVerified;
  Result.Disks[0].IdentityMatched := False;
  Result.KnownLimitations := nil;
  SetLength(Result.KnownLimitations, 1);
  Result.KnownLimitations[0] := #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C5#$CD;
end;

function HwAllowsProfile(const A: THwSnapshot): Boolean;
begin
  Result := (A.Report = hrsFresh) and (A.ReportId <> '');
end;

function HwBlockReason(const A: THwSnapshot): string;
begin
  Result := '';
  case A.Report of
    hrsMissing:
      Result := #$FA#$D7#$A6#$D4#$D5' wsm-hwcheck '#$CE#$C5#$CD#$C1#$A4' '#$2D' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'.';
    hrsStale:
      Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$2D' '#$D0#$CF#$D4#$D2#$A6#$C2#$C5#$CE' '#$CE#$CF#$D7#$C9#$CA'.';
    hrsFresh:
      if A.ReportId = '' then
        Result := #$FA#$D7#$A6#$D4' '#$C2#$C5#$DA' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C1' '#$2D' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$C9' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1'.';
  end;
end;

function HwUsableDiskCount(const A: THwSnapshot): LongInt;
var
  i: LongInt;
begin
  Result := 0;
  for i := 0 to High(A.Disks) do
    if A.Disks[i].IdentityEvaluated and A.Disks[i].IdentityMatched
      and (not A.Disks[i].Removable) then
      Inc(Result);
end;

function HwSelectedDiskAvailable(const A: THwSnapshot): Boolean;
begin
  Result := (A.SelectedDiskIndex >= 0)
    and (A.SelectedDiskIndex <= High(A.Disks));
  if not Result then
    Exit;
  Result := A.Disks[A.SelectedDiskIndex].IdentityEvaluated
    and A.Disks[A.SelectedDiskIndex].IdentityMatched
    and (not A.Disks[A.SelectedDiskIndex].Removable);
end;

end.
