{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Образ завантаження ядра своїми засобами, без sgdisk, mkfs.vfat, mcopy й dd:

    wsm_boot_image ОБРАЗ ESP BOOTX64.EFI kernel-x86_64

  ОБРАЗ: 16 МіБ, GPT з одним розділом ESP (LBA 2048..30719). ESP: той самий
  розділ окремим файлом (його бере й складальник ISO). Файлова система FAT12:
  розділ замалий для FAT32, а ISO (El Torito) не приймає великий.
  Однакові входи дають однакові байти: час 1980-01-01, ідентифікатори сталі.
}
program wsm_boot_image;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, wsm_gpt_image;

const
  ImageSectors = 32768;
  EspFirst = 2048;
  EspSectors = 28672;
  Sector = 512;
  PerCluster = 8;
  ClusterBytes = PerCluster * Sector;
  FatSectors = 11;
  RootEntries = 512;
  RootStart = 1 + 2 * FatSectors;
  DataStart = RootStart + RootEntries * 32 div Sector;
  Clusters = (EspSectors - DataStart) div PerCluster;    { < 4085, тобто FAT12 }

  DiskGuid = '57534D4F-4B30-4D30-8000-000000000001';
  EspGuid = '57534D4F-4B30-4D30-8000-000000000002';

var
  Esp: TBytes;
  NextCluster: LongWord = 2;

procedure Fail(const What: string);
begin
  WriteLn(StdErr, 'wsm_boot_image: ', What);
  Halt(1);
end;

procedure Put16(At: LongInt; V: Word);
begin
  Esp[At] := V and $FF;
  Esp[At + 1] := V shr 8;
end;

procedure Put32(At: LongInt; V: LongWord);
begin
  Put16(At, V and $FFFF);
  Put16(At + 2, V shr 16);
end;

procedure PutText(At: LongInt; const S: AnsiString);
begin
  Move(S[1], Esp[At], Length(S));
end;

procedure SetFat(Cluster, Value: LongWord);
var
  Copy_, At: LongInt;
begin
  for Copy_ := 0 to 1 do
  begin
    At := (1 + Copy_ * FatSectors) * Sector + Cluster + Cluster div 2;
    if Odd(Cluster) then
    begin
      Esp[At] := (Esp[At] and $0F) or ((Value shl 4) and $F0);
      Esp[At + 1] := (Value shr 4) and $FF;
    end
    else
    begin
      Esp[At] := Value and $FF;
      Esp[At + 1] := (Esp[At + 1] and $F0) or ((Value shr 8) and $0F);
    end;
  end;
end;

function ClusterAt(Cluster: LongWord): LongInt;
begin
  Result := (DataStart + LongInt(Cluster - 2) * PerCluster) * Sector;
end;

{ Безперервний ланцюг на Bytes байтів; повертає перший кластер (0 для порожнього). }
function Chain(Bytes: Int64): LongWord;
var
  Count, I: LongWord;
begin
  Count := (Bytes + ClusterBytes - 1) div ClusterBytes;
  if Count = 0 then
    Exit(0);
  if NextCluster + Count > Clusters + 2 then
    Fail('файли не вміщуються в ESP');
  Result := NextCluster;
  for I := 0 to Count - 1 do
    if I = Count - 1 then
      SetFat(Result + I, $FFF)
    else
      SetFat(Result + I, Result + I + 1);
  Inc(NextCluster, Count);
end;

procedure DirEntry(At: LongInt; const Short: AnsiString; Attr: Byte; First, Size: LongWord);
begin
  if Length(Short) <> 11 then
    Fail('коротке ім''я не з 11 знаків');
  PutText(At, Short);
  Esp[At + 11] := Attr;
  Put16(At + 16, $0021);    { створено 1980-01-01 }
  Put16(At + 18, $0021);
  Put16(At + 24, $0021);    { змінено }
  Put16(At + 26, First);
  Put32(At + 28, Size);
end;

{ Один запис довгого імені на рівно 13 знаків перед коротким. }
procedure LongName13(At: LongInt; const Name, Short: AnsiString);
const
  Offs: array[0..12] of Byte = (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);
var
  I: LongInt;
  Sum: Byte;
begin
  if Length(Name) <> 13 then
    Fail('довге ім''я має бути з 13 знаків');
  Sum := 0;
  for I := 1 to 11 do
    Sum := Byte(((Sum and 1) shl 7) + (Sum shr 1) + Ord(Short[I]));
  Esp[At] := $41;
  Esp[At + 11] := $0F;
  Esp[At + 13] := Sum;
  for I := 0 to 12 do
    Put16(At + Offs[I], Ord(Name[I + 1]));
end;

function AddDir(Parent: LongWord): LongWord;
begin
  Result := Chain(ClusterBytes);
  DirEntry(ClusterAt(Result), '.          ', $10, Result, 0);
  DirEntry(ClusterAt(Result) + 32, '..         ', $10, Parent, 0);
end;

{ Прочитати файл хоста в нові кластери. }
function AddFile(const Path: string; out Size: LongWord): LongWord;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if (F.Size < 1) or (F.Size > Int64(Clusters) * ClusterBytes) then
      Fail('недопустимий розмір: ' + Path);
    Size := F.Size;
    Result := Chain(Size);
    F.ReadBuffer(Esp[ClusterAt(Result)], Size);
  finally
    F.Free;
  end;
end;

procedure BuildEsp(const Loader, Kernel: string);
var
  Efi, Boot, First, Size: LongWord;
  Root: LongInt;
begin
  SetLength(Esp, EspSectors * Sector);
  FillChar(Esp[0], Length(Esp), 0);
  Esp[0] := $EB; Esp[1] := $3C; Esp[2] := $90;
  PutText(3, 'WSMVYSHN');
  Put16(11, Sector);
  Esp[13] := PerCluster;
  Put16(14, 1);                  { зарезервовані сектори }
  Esp[16] := 2;                  { дві копії FAT }
  Put16(17, RootEntries);
  Put16(19, EspSectors);
  Esp[21] := $F8;
  Put16(22, FatSectors);
  Put16(24, 63);
  Put16(26, 255);
  Put32(28, EspFirst);
  Esp[36] := $80;
  Esp[38] := $29;
  Put32(39, $57534D4F);
  PutText(43, 'NO NAME    ');
  PutText(54, 'FAT12   ');
  Esp[510] := $55; Esp[511] := $AA;
  SetFat(0, $FF8);
  SetFat(1, $FFF);

  Root := RootStart * Sector;
  Efi := AddDir(0);
  DirEntry(Root, 'EFI        ', $10, Efi, 0);
  Boot := AddDir(Efi);
  DirEntry(ClusterAt(Efi) + 64, 'BOOT       ', $10, Boot, 0);
  First := AddFile(Loader, Size);
  DirEntry(ClusterAt(Boot) + 64, 'BOOTX64 EFI', $20, First, Size);
  First := AddFile(Kernel, Size);
  LongName13(Root + 32, 'kernel-x86_64', 'KERNEL~1   ');
  DirEntry(Root + 64, 'KERNEL~1   ', $20, First, Size);
end;

procedure WriteImage(const ImagePath, EspPath: string);
var
  F: TFileStream;
  Head, Tail: TBytes;
  Entries: TGptEntries;
begin
  F := TFileStream.Create(EspPath, fmCreate);
  try
    F.WriteBuffer(Esp[0], Length(Esp));
  finally
    F.Free;
  end;
  SetLength(Entries, 1);
  Entries[0].TypeGuid := GuidEsp;
  Entries[0].UniqueGuid := EspGuid;
  Entries[0].FirstLba := EspFirst;
  Entries[0].LastLba := EspFirst + EspSectors - 1;
  Entries[0].Name := 'EFI System';
  GptBuildTables(ImageSectors, DiskGuid, Entries, Head, Tail);
  F := TFileStream.Create(ImagePath, fmCreate);
  try
    F.Size := Int64(ImageSectors) * Sector;
    F.Position := 0;
    F.WriteBuffer(Head[0], Length(Head));
    F.Position := Int64(EspFirst) * Sector;
    F.WriteBuffer(Esp[0], Length(Esp));
    F.Position := Int64(ImageSectors) * Sector - Length(Tail);
    F.WriteBuffer(Tail[0], Length(Tail));
  finally
    F.Free;
  end;
end;

begin
  if ParamCount <> 4 then
    Fail('використання: wsm_boot_image ОБРАЗ ESP BOOTX64.EFI kernel-x86_64');
  BuildEsp(ParamStr(3), ParamStr(4));
  WriteImage(ParamStr(1), ParamStr(2));
end.
