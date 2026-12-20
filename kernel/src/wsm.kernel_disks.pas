{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: м╕ст м╕ж ре╓стром диск╕в ядра (wsm_disk_list) ╕ шаром ОС, з якого чита╓ в╕кно ~Диски~.

  Хуки ставляться один раз на початку ядра. Ре╓стр наповнюють драйвери лише тод╕, коли сам╕
  довели читання у в╕ртуальн╕й машин╕: на ф╕зичн╕й машин╕ в режим╕ огляду ре╓стр порожн╕й,
  тож в╕кно не чита╓ н╕чого. Запису через цей м╕ст нема.

  WsmKernelDisksReport друку╓ для приймальн╕ те, що покаже в╕кно: т╕ сам╕ рядки з vy_disk_view.
}
unit wsm.kernel_disks;

{$mode objfpc}{$H+}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

procedure WsmKernelDisksInstall;
procedure WsmKernelDisksReport;

implementation

uses
  wsm.serial,
  wsm_block,
  wsm_disk_list,
  vy_os,
  vy_os_types,
  vy_disk_view;

function OsInfo(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
var
  S: ShortString;
begin
  Result := WsmDiskInfo(Index, S, Sectors);
  if Result then
    Name := S
  else
    Name := '';
end;

function OsRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  B: TBlockBuffer;
begin
  case WsmDiskRead(Index, Lba, B) of
    wdrOk: Result := OsDiskOk;
    wdrNone: Result := OsDiskNone;
    wdrRange: Result := OsDiskRange;
  else
    Result := OsDiskFail;
  end;
  Move(B[0], Data[0], SizeOf(Data));
end;

procedure WsmKernelDisksInstall;
begin
  OsSetDiskHooks(@OsInfo, @OsRead);
end;

procedure SayRow(Disk: LongInt; Sector: QWord; Row: LongInt);
var
  Line: AnsiString;
begin
  Line := DiskViewLine(Row);
  Say('WSM-K6 DISKWIN disk=');
  SayDec(Disk);
  Say(' sector=');
  SayDec(Sector);
  Say(' row=');
  SayDec(Row);
  Say(' text=');
  Say(PAnsiChar(Line));
  Say(#10);
end;

procedure SayView(Disk: LongInt);
var
  Row: LongInt;
begin
  { Ус╕ рядки, що ╖х малю╓ в╕кно, кр╕м порожн╕х. }
  for Row := 0 to DiskViewRows - 1 do
    if DiskViewLine(Row) <> '' then
      SayRow(Disk, DiskViewSectorNumber, Row);
end;

procedure WsmKernelDisksReport;
var
  N, I: LongInt;
  Name: AnsiString;
  Sectors: QWord;
begin
  N := OsDiskCount;
  Say('WSM-K6 DISKS count=');
  SayDec(N);
  Say(#10);
  if N = 0 then
  begin
    DiskViewReset;
    SayRow(-1, 0, 0);
    Exit;
  end;
  DiskViewReset;
  for I := 0 to N - 1 do
  begin
    OsDiskInfo(I, Name, Sectors);
    Say('WSM-K6 DISKS disk=');
    SayDec(I);
    Say(' sectors=');
    SayDec(Sectors);
    Say(' name=');
    Say(PAnsiChar(Name));
    Say(#10);
    { Сектор 0; пот╕м перех╕д на сектор за межами диска, що ма╓ дати помилку у в╕кн╕, а не байти. }
    SayView(I);
    { Сектор 1: на завантажувальному образ╕ це GPT-заголовок ~EFI PART~, тобто реальн╕ ненульов╕ дан╕. }
    if Sectors > 1 then
    begin
      DiskViewMoveSector(1);
      SayRow(I, DiskViewSectorNumber, 4);
    end;
    DiskViewGoto(Sectors);
    SayRow(I, Sectors, 3);
    DiskViewNextDisk;
  end;
end;

end.
