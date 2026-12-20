{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перегляд плану розм╕тки для ╕нсталятора.

  Це лише ПЛАН, як у tools/pascal/wsm_partition.pas: н╕чого не викону╓ться, жоден файл не
  в╕дкрива╓ться, жоден пристр╕й не чита╓ться. Вх╕д це зн╕мок обладнання (диск, прошивка, чи диск
  трима╓ працюючу систему), вих╕д це текст розм╕тки й в╕дбиток цього тексту.

  Що тут навмисно НЕ робиться:
    * не перев╕ря╓ться п╕дтвердження (acknowledgement): це крок згоди, який FPC не створю╓;
    * не запуска╓ться sgdisk ╕ не складаються його команди: перегляд показу╓ розм╕тку, а не д╕ю;
    * в╕дбиток це FNV-1a 64 в╕д канон╕чного тексту, а не sha256: в╕н в╕др╕зня╓ плани м╕ж собою, але
      не ╓ криптограф╕чним доказом. Криптограф╕чна згода лиша╓ться за кроком згоди.

  Порядок в╕дмов той самий, що в wsm_partition.pas: спершу найнебезпечн╕ше. }
unit vy_install_plan;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  SysUtils, vy_install_hw;

const
  PlanEspMib = 512;
  PlanBiosBootMib = 1;
  PlanMinRootMib = 12 * 1024;

{ Порожн╕й рядок означа╓, що план складено; ╕накше це причина в╕дмови. Summary: рядки через #10.
  Digest: 'fnv1a64:' + 16 hex. }
function InstallerPlanPreview(const Hw: THwSnapshot; DiskIndex: LongInt;
  var Summary, Digest: string): string;

function InstallerPlanWholeDevice(const Path: string): Boolean;

{ В╕дбиток тексту FNV-1a 64 у вигляд╕ 'fnv1a64:<16 hex>'.
  Винесено в interface, щоб в╕дбиток плану можна було перев╕рити
  опубл╕кованими векторами. }
function Fnv1a64Text(const S: string): string;

implementation

function InstallerPlanWholeDevice(const Path: string): Boolean;
var
  Base: string;
  I: LongInt;
  SeenN: Boolean;
begin
  Result := False;
  if Copy(Path, 1, 5) <> '/dev/' then
    Exit;
  Base := Copy(Path, 6, Length(Path) - 5);
  if Base = '' then
    Exit;
  if ((Copy(Base, 1, 2) = 'sd') or (Copy(Base, 1, 2) = 'vd') or
      (Copy(Base, 1, 2) = 'hd')) and (Length(Base) = 3) then
  begin
    Result := (Base[3] >= 'a') and (Base[3] <= 'z');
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
    Result := SeenN;
    Exit;
  end;
  if Copy(Base, 1, 6) = 'mmcblk' then
  begin
    if Length(Base) = 6 then
      Exit;
    for I := 7 to Length(Base) do
      if not ((Base[I] >= '0') and (Base[I] <= '9')) then
        Exit;
    Result := True;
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
  Result := 'fnv1a64:' + Digits;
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
    Exit(D.Name + ' не ╓ ц╕лим блоковим пристро╓м: розд╕ли й образи в╕дхилено');
  if (Hw.Firmware <> 'uefi') and (Hw.Firmware <> 'bios') then
    Exit('прошивка нев╕дома: потр╕бно uefi або bios');
  if not D.HoldsKnown then
    Exit('не в╕домо, чи ' + D.Name + ' трима╓ працюючу систему: плану не складено');
  if D.HoldsRunning then
    Exit(D.Name + ' трима╓ систему, з яко╖ ми працю╓мо');
  if D.SizeBytes < (Int64(PlanMinRootMib) + PlanEspMib) * 1024 * 1024 then
    Exit(Format('%s замалий: потр╕бно щонайменше %d М╕Б', [D.Name, PlanMinRootMib + PlanEspMib]));

  Cursor := 1;
  if Hw.Firmware = 'bios' then
  begin
    First := Format('1: %d-%d М╕Б, ef02, wsm-bios-boot', [Cursor, Cursor + PlanBiosBootMib]);
    Inc(Cursor, PlanBiosBootMib);
  end
  else
  begin
    First := Format('1: %d-%d М╕Б, ef00, wsm-esp', [Cursor, Cursor + PlanEspMib]);
    Inc(Cursor, PlanEspMib);
  end;
  Summary := Format('%s, %s, %d М╕Б', [D.Name, Hw.Firmware, D.SizeBytes div (1024 * 1024)]) + #10 +
    First + #10 + Format('2: в╕д %d М╕Б до к╕нця диска, 8300, wsm-root', [Cursor]);
  Digest := Fnv1a64Text(Summary);
  Result := '';
end;

end.
