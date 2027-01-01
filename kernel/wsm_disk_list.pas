{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: реєстр дисків, які ядро справді підняло й може читати, для вікна ~Диски~.

  Чиста логіка без заліза. Драйвер (SATA, NVMe, VirtIO) додає запис лише після того, як довів
  читання сектора на цьому диску у віртуальній машині; на фізичній машині в режимі огляду
  записів нема, тож вікно нічого не читає. Реєстр тримає назву, кількість секторів і
  процедуру читання, і сам перевіряє індекс та межі: драйвер не мусить бути єдиним захистом.
  Запису тут немає: тип процедури запису просто не існує.
}
unit wsm_disk_list;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm_block;

const
  WSM_DISK_MAX = 8;

type
  { Результат читання через реєстр. }
  TWsmDiskResult = (wdrOk, wdrNone, wdrRange, wdrFail);

  { Читає сектор Lba диска, що його додав драйвер. Context це те, що драйвер передав у WsmDiskAdd
    (номер порту, нічого). Повертає False, якщо драйвер не прочитав. }
  TWsmDiskReadProc = function(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;

{ Додає диск. False, якщо реєстр повний, назва порожня, секторів нуль або нема процедури читання. }
function WsmDiskAdd(const Name: ShortString; Sectors: QWord; Read: TWsmDiskReadProc;
  Context: PtrUInt): Boolean;
function WsmDiskCount: LongInt;
function WsmDiskInfo(Index: LongInt; var Name: ShortString; var Sectors: QWord): Boolean;
{ Перевіряє індекс і межі, тоді читає. За будь-якої невдачі Buffer заповнений нулями. }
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
    begin WsmDiskAdd := False; Exit; end;
  Entries[Used].Name := Name;
  Entries[Used].Sectors := Sectors;
  Entries[Used].Read := Read;
  Entries[Used].Context := Context;
  Inc(Used);
  WsmDiskAdd := True;
end;

function WsmDiskCount: LongInt;
begin
  WsmDiskCount := Used;
end;

function WsmDiskInfo(Index: LongInt; var Name: ShortString; var Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  WsmDiskInfo := (Index >= 0) and (Index < Used);
  if WsmDiskInfo then
  begin
    Name := Entries[Index].Name;
    Sectors := Entries[Index].Sectors;
  end;
end;

function WsmDiskRead(Index: LongInt; Lba: QWord; var Buffer: TBlockBuffer): TWsmDiskResult;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  if (Index < 0) or (Index >= Used) then
    begin WsmDiskRead := wdrNone; Exit; end;
  if Lba >= Entries[Index].Sectors then
    begin WsmDiskRead := wdrRange; Exit; end;
  if Entries[Index].Read(Entries[Index].Context, Lba, Buffer) then
    WsmDiskRead := wdrOk
  else
  begin
    FillChar(Buffer, SizeOf(Buffer), 0);
    WsmDiskRead := wdrFail;
  end;
end;

procedure WsmDiskClear;
begin
  Used := 0;
end;

end.
