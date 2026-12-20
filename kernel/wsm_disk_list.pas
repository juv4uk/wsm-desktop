{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: ре╓стр диск╕в, як╕ ядро справд╕ п╕дняло й може читати, для в╕кна ~Диски~.

  Чиста лог╕ка без зал╕за. Драйвер (SATA, NVMe, VirtIO) дода╓ запис лише п╕сля того, як дов╕в
  читання сектора на цьому диску у в╕ртуальн╕й машин╕; на ф╕зичн╕й машин╕ в режим╕ огляду
  запис╕в нема, тож в╕кно н╕чого не чита╓. Ре╓стр трима╓ назву, к╕льк╕сть сектор╕в ╕
  процедуру читання, ╕ сам перев╕ря╓ ╕ндекс та меж╕: драйвер не мусить бути ╓диним захистом.
  Запису тут нема╓: тип процедури запису просто не ╕сну╓.
}
unit wsm_disk_list;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm_block;

const
  WSM_DISK_MAX = 8;

type
  { Результат читання через ре╓стр. }
  TWsmDiskResult = (wdrOk, wdrNone, wdrRange, wdrFail);

  { Чита╓ сектор Lba диска, що його додав драйвер. Context це те, що драйвер передав у WsmDiskAdd
    (номер порту, н╕чого). Поверта╓ False, якщо драйвер не прочитав. }
  TWsmDiskReadProc = function(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;

{ Дода╓ диск. False, якщо ре╓стр повний, назва порожня, сектор╕в нуль або нема процедури читання. }
function WsmDiskAdd(const Name: ShortString; Sectors: QWord; Read: TWsmDiskReadProc;
  Context: PtrUInt): Boolean;
function WsmDiskCount: LongInt;
function WsmDiskInfo(Index: LongInt; out Name: ShortString; out Sectors: QWord): Boolean;
{ Перев╕ря╓ ╕ндекс ╕ меж╕, тод╕ чита╓. За будь-яко╖ невдач╕ Buffer заповнений нулями. }
function WsmDiskRead(Index: LongInt; Lba: QWord; var Buffer: TBlockBuffer): TWsmDiskResult;
procedure WsmDiskClear;

implementation

type
  TEntry = record
    Name: ShortString;
    Sectors: QWord;
    Read: TWsmDiskReadProc;
    Context: PtrUInt;
  end;

var
  Entries: array[0..WSM_DISK_MAX - 1] of TEntry;
  Used: LongInt = 0;

function WsmDiskAdd(const Name: ShortString; Sectors: QWord; Read: TWsmDiskReadProc;
  Context: PtrUInt): Boolean;
begin
  if (Used >= WSM_DISK_MAX) or (Length(Name) = 0) or (Sectors = 0) or (not Assigned(Read)) then
    Exit(False);
  Entries[Used].Name := Name;
  Entries[Used].Sectors := Sectors;
  Entries[Used].Read := Read;
  Entries[Used].Context := Context;
  Inc(Used);
  Result := True;
end;

function WsmDiskCount: LongInt;
begin
  Result := Used;
end;

function WsmDiskInfo(Index: LongInt; out Name: ShortString; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := (Index >= 0) and (Index < Used);
  if Result then
  begin
    Name := Entries[Index].Name;
    Sectors := Entries[Index].Sectors;
  end;
end;

function WsmDiskRead(Index: LongInt; Lba: QWord; var Buffer: TBlockBuffer): TWsmDiskResult;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  if (Index < 0) or (Index >= Used) then
    Exit(wdrNone);
  if Lba >= Entries[Index].Sectors then
    Exit(wdrRange);
  if Entries[Index].Read(Entries[Index].Context, Lba, Buffer) then
    Result := wdrOk
  else
  begin
    FillChar(Buffer, SizeOf(Buffer), 0);
    Result := wdrFail;
  end;
end;

procedure WsmDiskClear;
begin
  Used := 0;
end;

end.
