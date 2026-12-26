{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: міст між реєстром дисків ядра (wsm_disk_list) і шаром ОС, з якого читає вікно ~Диски~.

  Хуки ставляться один раз на початку ядра. Реєстр наповнюють драйвери лише тоді, коли самі
  довели читання у віртуальній машині: на фізичній машині в режимі огляду реєстр порожній,
  тож вікно не читає нічого. Запису через цей міст нема.

  WsmKernelDisksReport друкує для приймальні те, що покаже вікно: ті самі рядки з vy_disk_view.
}
unit wsm.kernel_disks;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$J-}{$CODEPAGE UTF8}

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
  vy_disk_view,
  vy_faily_view;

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
  { Усі рядки, що їх малює вікно, крім порожніх. }
  for Row := 0 to DiskViewRows - 1 do
    if DiskViewLine(Row) <> '' then
      SayRow(Disk, DiskViewSectorNumber, Row);
end;

{ Що покаже вікно ~Диски~ в режимі файлів: томи FAT і корінь першого з них. }
procedure SayFiles;
var
  Line: AnsiString;
  Row, Pass: LongInt;
begin
  FailyReset;
  for Pass := 0 to 1 do
  begin
    for Row := 0 to FailyRows - 1 do
    begin
      Line := FailyLine(Row);
      if Line = '' then
        Continue;
      Say('WSM-K6 FILESWIN row=');
      SayDec(Row);
      Say(' text=');
      Say(PAnsiChar(Line));
      Say(#10);
    end;
    if not FailyCanOpen then
      Break;
    FailyOpen;
  end;
  FailyReset;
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
    { Сектор 0; потім перехід на сектор за межами диска, що має дати помилку у вікні, а не байти. }
    SayView(I);
    { Сектор 1: на завантажувальному образі це GPT-заголовок ~EFI PART~, тобто реальні ненульові дані. }
    if Sectors > 1 then
    begin
      DiskViewMoveSector(1);
      SayRow(I, DiskViewSectorNumber, 4);
    end;
    DiskViewGoto(Sectors);
    SayRow(I, Sectors, 3);
    DiskViewNextDisk;
  end;
  SayFiles;
end;

end.
