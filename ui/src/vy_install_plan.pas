{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перегляд плану розмітки для інсталятора.

  Це лише ПЛАН, як у tools/pascal/wsm_partition.pas: нічого не виконується, жоден файл не
  відкривається, жоден пристрій не читається. Вхід це знімок обладнання (диск, прошивка, чи диск
  тримає працюючу систему), вихід це текст розмітки й відбиток цього тексту.

  Що тут навмисно НЕ робиться:
    * не перевіряється підтвердження (acknowledgement): це крок згоди, який FPC не створює;
    * не запускається sgdisk і не складаються його команди: перегляд показує розмітку, а не дію;
    * відбиток це FNV-1a 64 від канонічного тексту, а не sha256: він відрізняє плани між собою, але
      не є криптографічним доказом. Криптографічна згода лишається за кроком згоди.

  Порядок відмов той самий, що в wsm_partition.pas: спершу найнебезпечніше. }
unit vy_install_plan;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, vy_install_hw;

const
  PlanEspMib = 512;
  PlanBiosBootMib = 1;
  PlanMinRootMib = 12 * 1024;

{ Порожній рядок означає, що план складено; інакше це причина відмови. Summary: рядки через #10.
  Digest: 'fnv1a64:' + 16 hex. }
function InstallerPlanPreview(const Hw: THwSnapshot; DiskIndex: LongInt;
  var Summary, Digest: string): string;

function InstallerPlanWholeDevice(const Path: string): Boolean;

{ Відбиток тексту FNV-1a 64 у вигляді 'fnv1a64:<16 hex>'.
  Винесено в interface, щоб відбиток плану можна було перевірити
  опублікованими векторами. }
function Fnv1a64Text(const S: string): string;

implementation

function InstallerPlanWholeDevice(const Path: string): Boolean;
var
  Base: string;
  I: LongInt;
  SeenN: Boolean;
begin
  InstallerPlanWholeDevice := False;
  if Copy(Path, 1, 5) <> '/dev/' then
    Exit;
  Base := Copy(Path, 6, Length(Path) - 5);
  if Base = '' then
    Exit;
  if ((Copy(Base, 1, 2) = 'sd') or (Copy(Base, 1, 2) = 'vd') or
      (Copy(Base, 1, 2) = 'hd')) and (Length(Base) = 3) then
  begin
    InstallerPlanWholeDevice := (Base[3] >= 'a') and (Base[3] <= 'z');
    Exit;
  end;
  if Copy(Base, 1, 4) = 'nvme' then
  begin
    SeenN := False;
    for I := 5 to Length(Base) do
      if Base[I] = 'n' then
        SeenN := True
      else if not ((Base[I] >= '0') and (Base[I] <= '9')) then
        Exit;
    InstallerPlanWholeDevice := SeenN;
    Exit;
  end;
  if Copy(Base, 1, 6) = 'mmcblk' then
  begin
    if Length(Base) = 6 then
      Exit;
    for I := 7 to Length(Base) do
      if not ((Base[I] >= '0') and (Base[I] <= '9')) then
        Exit;
    InstallerPlanWholeDevice := True;
  end;
end;

function Fnv1a64Text(const S: string): string;
const
  Hex = '0123456789abcdef';
var
  H: QWord;
  I: LongInt;
  Digits: string;
begin
  H := QWord($CBF29CE484222325);
  for I := 1 to Length(S) do
    H := (H xor Byte(S[I])) * QWord($100000001B3);
  Digits := '';
  for I := 15 downto 0 do
    Digits := Digits + Hex[((H shr (I * 4)) and $F) + 1];
  Fnv1a64Text := 'fnv1a64:' + Digits;
end;

function InstallerPlanPreview(const Hw: THwSnapshot; DiskIndex: LongInt;
  var Summary, Digest: string): string;
var
  D: THwDisk;
  Cursor: LongInt;
  First: string;
begin
  Summary := '';
  Digest := '';
  if (DiskIndex < 0) or (DiskIndex >= Length(Hw.Disks)) then
    Exit('диск не обрано');
  D := Hw.Disks[DiskIndex];
  if not InstallerPlanWholeDevice(D.Name) then
    Exit(D.Name + ' не є цілим блоковим пристроєм: розділи й образи відхилено');
  if (Hw.Firmware <> 'uefi') and (Hw.Firmware <> 'bios') then
    Exit('прошивка невідома: потрібно uefi або bios');
  if not D.HoldsKnown then
    Exit('не відомо, чи ' + D.Name + ' тримає працюючу систему: плану не складено');
  if D.HoldsRunning then
    Exit(D.Name + ' тримає систему, з якої ми працюємо');
  if D.SizeBytes < (Int64(PlanMinRootMib) + PlanEspMib) * 1024 * 1024 then
    Exit(Format('%s замалий: потрібно щонайменше %d МіБ', [D.Name, PlanMinRootMib + PlanEspMib]));

  Cursor := 1;
  if Hw.Firmware = 'bios' then
  begin
    First := Format('1: %d-%d МіБ, ef02, wsm-bios-boot', [Cursor, Cursor + PlanBiosBootMib]);
    Inc(Cursor, PlanBiosBootMib);
  end
  else
  begin
    First := Format('1: %d-%d МіБ, ef00, wsm-esp', [Cursor, Cursor + PlanEspMib]);
    Inc(Cursor, PlanEspMib);
  end;
  Summary := Format('%s, %s, %d МіБ', [D.Name, Hw.Firmware, D.SizeBytes div (1024 * 1024)]) + #10 +
    First + #10 + Format('2: від %d МіБ до кінця диска, 8300, wsm-root', [Cursor]);
  Digest := Fnv1a64Text(Summary);
  InstallerPlanPreview := '';
end;

end.
