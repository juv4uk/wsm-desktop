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

{$mode objfpc}{$H+}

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
    Exit(#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'');
  D := Hw.Disks[DiskIndex];
  if not InstallerPlanWholeDevice(D.Name) then
    Exit(D.Name + ' '#$CE#$C5' '#$A4' '#$C3#$A6#$CC#$C9#$CD' '#$C2#$CC#$CF#$CB#$CF#$D7#$C9#$CD' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A4#$CD': '#$D2#$CF#$DA#$C4#$A6#$CC#$C9' '#$CA' '#$CF#$C2#$D2#$C1#$DA#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  if (Hw.Firmware <> 'uefi') and (Hw.Firmware <> 'bios') then
    Exit(#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1': '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' uefi '#$C1#$C2#$CF' bios');
  if not D.HoldsKnown then
    Exit(#$CE#$C5' '#$D7#$A6#$C4#$CF#$CD#$CF', '#$DE#$C9' ' + D.Name + ' '#$D4#$D2#$C9#$CD#$C1#$A4' '#$D0#$D2#$C1#$C3#$C0#$C0#$DE#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D0#$CC#$C1#$CE#$D5' '#$CE#$C5' '#$D3#$CB#$CC#$C1#$C4#$C5#$CE#$CF'');
  if D.HoldsRunning then
    Exit(D.Name + ' '#$D4#$D2#$C9#$CD#$C1#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5', '#$DA' '#$D1#$CB#$CF#$A7' '#$CD#$C9' '#$D0#$D2#$C1#$C3#$C0#$A4#$CD#$CF'');
  if D.SizeBytes < (Int64(PlanMinRootMib) + PlanEspMib) * 1024 * 1024 then
    Exit(Format('%s '#$DA#$C1#$CD#$C1#$CC#$C9#$CA': '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' '#$DD#$CF#$CE#$C1#$CA#$CD#$C5#$CE#$DB#$C5' %d '#$ED#$A6#$E2'', [D.Name, PlanMinRootMib + PlanEspMib]));

  Cursor := 1;
  if Hw.Firmware = 'bios' then
  begin
    First := Format('1: %d-%d '#$ED#$A6#$E2', ef02, wsm-bios-boot', [Cursor, Cursor + PlanBiosBootMib]);
    Inc(Cursor, PlanBiosBootMib);
  end
  else
  begin
    First := Format('1: %d-%d '#$ED#$A6#$E2', ef00, wsm-esp', [Cursor, Cursor + PlanEspMib]);
    Inc(Cursor, PlanEspMib);
  end;
  Summary := Format('%s, %s, %d '#$ED#$A6#$E2'', [D.Name, Hw.Firmware, D.SizeBytes div (1024 * 1024)]) + #10 +
    First + #10 + Format('2: '#$D7#$A6#$C4' %d '#$ED#$A6#$E2' '#$C4#$CF' '#$CB#$A6#$CE#$C3#$D1' '#$C4#$C9#$D3#$CB#$C1', 8300, wsm-root', [Cursor]);
  Digest := Fnv1a64Text(Summary);
  Result := '';
end;

end.
