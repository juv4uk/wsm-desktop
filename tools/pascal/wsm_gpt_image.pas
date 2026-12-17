{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Запис і перевірка GPT у ФАЙЛ-ОБРАЗІ (#1653, зріз 1).

  Межа безпеки Linux-host: запис не відкриває цільовий пристрій. Прямі шляхи
  під /dev, /proc, /sys та Windows device-подібні шляхи відхиляються.
  Для запису атомарно створюється приватна тека <шлях>.partial/ (0700), файл
  відкривається з O_EXCL|O_NOFOLLOW (0600), а тип перевіряється через fstat
  того самого дескриптора до першого запису. Готовий образ публікується hard-link:
  операція атомарно відмовляє, якщо кінцева назва вже зайнята; нічого не замінює.
  Для читання O_NOFOLLOW|O_NONBLOCK і fstat передують будь-якому читанню.
  На не-Linux хостах запис і перевірка відмовляють, доки немає рівноцінного шляху.

  Що пишеться: захисний MBR, основна й резервна таблиці GPT (128 записів по 128
  байтів), CRC32 заголовків і таблиць. Решта образу розріджена (нулі). ФС усередині
  розділів сюди не входить: форматування ESP і розділу /bazar окремі зрізи, а
  вибір ФС для /bazar лишається за #1328. Розділ /bazar тут має тип «Linux
  filesystem data», власного GUID типу ми не вигадуємо.

  Відтворюваність: усі GUID виводяться з SHA-256 від (Seed, роль), тому ті самі
  входи дають побайтово той самий образ.
}
{$mode objfpc}{$H+}

unit wsm_gpt_image;

interface

uses
  SysUtils, Classes;

const
  GptSectorSize = 512;
  GptEntryCount = 128;
  GptEntrySize = 128;
  GptTableSectors = 32;            { 128 * 128 / 512 }
  GptHeadSectors = 34;             { MBR + заголовок + таблиця }
  GptTailSectors = 33;             { резервна таблиця + заголовок }
  GptAlignSectors = 2048;          { 1 МіБ }
  GptMinImageBytes = Int64(64) * 1024 * 1024;
  GptMaxImageBytes = Int64(1) * 1024 * 1024 * 1024 * 1024;
  GptMaxNameChars = 36;

  GuidEsp = 'C12A7328-F81F-11D2-BA4B-00A0C93EC93B';
  GuidLinuxData = '0FC63DAF-8483-4772-8E79-3D69D8477DE4';

type
  TGptEntry = record
    TypeGuid: string;
    UniqueGuid: string;
    FirstLba: QWord;
    LastLba: QWord;
    Name: string;
  end;
  TGptEntries = array of TGptEntry;

  TGptSummary = record
    DiskGuid: string;
    TotalSectors: QWord;
    FirstUsable: QWord;
    LastUsable: QWord;
    Entries: TGptEntries;
  end;

function GptCrc32(const Data: TBytes; Offset, Count: SizeInt): LongWord;

{ '' якщо шлях можна використати; інакше причина відмови. Нічого не відкриває. }
function GptPathRefusal(const Path: string): string;

{ Детермінований GUID (версія 4, варіант RFC 4122) з Seed і ролі. }
function GptDerivedGuid(const Seed, Role: string): string;

{ ESP на першому МіБ і розділ /bazar від кінця ESP до останнього корисного LBA. }
function GptDefaultLayout(SizeBytes: Int64; EspMib: Integer; const Seed: string;
  out Entries: TGptEntries; out Err: string): Boolean;

{ Перевіряє записи без запису на диск. }
function GptValidateEntries(TotalSectors: QWord; const Entries: TGptEntries;
  out Err: string): Boolean;

{ Сирий складальник таблиць без перевірки записів (для самотесту й writer-а).
  Head = перші 34 сектори, Tail = останні 33. }
procedure GptBuildTables(TotalSectors: QWord; const DiskGuid: string;
  const Entries: TGptEntries; out Head, Tail: TBytes);

function GptWriteImage(const Path: string; SizeBytes: Int64; const Seed: string;
  const Entries: TGptEntries; out Err: string): Boolean;
var
  Dir, AbsolutePath, BaseName, PartialName: string;
  Total: QWord;
  Head, Tail: TBytes;
{$IFDEF LINUX}
  ParentFD, StageFD, FD: cint;
  ParentStat, StageStat, FileStat: Stat;
  StageVerified, StageFileCreated: Boolean;
  ErrorText: string;
{$ENDIF}
begin
  Result := False;
  Err := GptPathRefusal(Path);
  if Err <> '' then
    Exit;
  if (SizeBytes < GptMinImageBytes) or (SizeBytes > GptMaxImageBytes) or
     ((SizeBytes mod GptSectorSize) <> 0) then
  begin
    Err := 'розмір образу має бути кратним 512 і в межах 64 МіБ..1 ТіБ';
    Exit;
  end;
  Total := QWord(SizeBytes) div GptSectorSize;
  if not GptValidateEntries(Total, Entries, Err) then
    Exit;

  AbsolutePath := ExpandFileName(Path);
  Dir := ExtractFileDir(AbsolutePath);
  BaseName := ExtractFileName(AbsolutePath);
  if (BaseName = '') or (BaseName = '.') or (BaseName = '..') then
  begin
    Err := 'кінцева назва образу некоректна';
    Exit;
  end;
  PartialName := BaseName + '.partial';

{$IFDEF LINUX}
  ParentFD := -1;
  StageFD := -1;
  FD := -1;
  StageVerified := False;
  StageFileCreated := False;
  try
    { Після open каталог закріплений дескриптором: наступні операції не
      розв'язують батьківський шлях повторно. }
    ParentFD := fpOpen(PChar(Dir), O_RDONLY or O_DIRECTORY or O_NOFOLLOW);
    if ParentFD < 0 then
    begin
      Err := 'не вдалося безпечно відкрити каталог призначення, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    if fpFStat(ParentFD, ParentStat) <> 0 then
    begin
      Err := 'fstat каталогу призначення не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if not fpS_ISDIR(ParentStat.st_mode) then
    begin
      Err := 'каталог призначення не є текою';
      Exit;
    end;
    { У спільній теці без sticky bit інший UID може прибрати або підмінити
      staging-запис. Такі каталоги відхиляємо до першої зміни. }
    if ((ParentStat.st_mode and $0012) <> 0) and
       ((ParentStat.st_mode and $0200) = 0) then
    begin
      Err := 'каталог призначення спільно доступний на запис без sticky bit';
      Exit;
    end;

    { mkdirat атомарно захоплює назву staging. Файл нижче відкривається
      відносно дескриптора саме цієї теки, а не через повторний пошук шляху. }
    if WsmMkdirAt(ParentFD, PChar(PartialName), TMode($1C0)) <> 0 then
    begin
      Err := 'не вдалося атомарно створити приватну staging-теку, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    StageFD := WsmOpenAt(ParentFD, PChar(PartialName),
      O_RDONLY or O_DIRECTORY or O_NOFOLLOW, 0);
    if StageFD < 0 then
    begin
      Err := 'не вдалося відкрити staging-дескриптор, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    if fpFStat(StageFD, StageStat) <> 0 then
    begin
      Err := 'fstat staging-теки не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if (not fpS_ISDIR(StageStat.st_mode)) or
       (StageStat.st_uid <> fpGetEUid) or
       ((StageStat.st_mode and $003F) <> 0) then
    begin
      Err := 'staging не належить процесу або доступний іншим користувачам';
      Exit;
    end;
    StageVerified := True;

    GptBuildTables(Total, GptDerivedGuid(Seed, 'disk'), Entries, Head, Tail);
    FD := WsmOpenAt(StageFD, PChar('image'),
      O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW or O_SYNC, TMode($180));
    if FD < 0 then
    begin
      Err := 'не вдалося ексклюзивно створити файл образу, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    StageFileCreated := True;
    if fpFStat(FD, FileStat) <> 0 then
    begin
      Err := 'fstat файла образу не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if (not fpS_ISREG(FileStat.st_mode)) or
       (FileStat.st_uid <> fpGetEUid) or (FileStat.st_nlink <> 1) then
    begin
      Err := 'відкритий дескриптор не є новим звичайним файлом';
      Exit;
    end;

    if not WriteExact(FD, Head, 0, Length(Head), ErrorText) then
    begin
      Err := 'запис заголовка: ' + ErrorText;
      Exit;
    end;
    if fpLSeek(FD, TOff(SizeBytes - Length(Tail)), SEEK_SET) < 0 then
    begin
      Err := 'перехід до резервної GPT не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if not WriteExact(FD, Tail, 0, Length(Tail), ErrorText) then
    begin
      Err := 'запис резервної GPT: ' + ErrorText;
      Exit;
    end;

    if fpClose(FD) <> 0 then
    begin
      FD := -1;
      Err := 'закриття образу не вдалося, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    FD := -1;

    { linkat без AT_REPLACE: поява BaseName між початком роботи й публікацією
      дає EEXIST. Джерело та ціль прив'язані до вже відкритих тек. }
    if WsmLinkAt(StageFD, PChar('image'), ParentFD, PChar(BaseName), 0) <> 0 then
    begin
      Err := 'не вдалося оприлюднити образ без заміни цілі, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    Result := True;
    Err := '';
  finally
    if FD >= 0 then
      fpClose(FD);
    { Прибираємо лише той запис, який самі створили у перевіреній теці.
      Якщо openat або fstat відмовили, чужу теку/файл не чіпаємо. }
    if StageVerified then
    begin
      if StageFileCreated then
        WsmUnlinkAt(StageFD, PChar('image'), 0);
      WsmUnlinkAt(ParentFD, PChar(PartialName), LinuxAtRemovedir);
    end;
    if StageFD >= 0 then
      fpClose(StageFD);
    if ParentFD >= 0 then
      fpClose(ParentFD);
  end;
{$ELSE}
  Err := 'безпечний запис образу поки підтримується лише на Linux';
{$ENDIF}
end;

function GptVerifyImage(const Path: string; out Summary: TGptSummary;
  out Err: string): Boolean;

implementation

uses
  bazar_sha256
{$IFDEF LINUX}
  , BaseUnix
{$ENDIF}
  ;

{$IFDEF LINUX}
const
  LinuxAtRemovedir = $0200;

function WsmOpenAt(DirFD: cint; Path: PChar; Flags: cint; Mode: TMode): cint;
  cdecl; external 'c' name 'openat';
function WsmMkdirAt(DirFD: cint; Path: PChar; Mode: TMode): cint;
  cdecl; external 'c' name 'mkdirat';
function WsmLinkAt(OldDirFD: cint; OldPath: PChar; NewDirFD: cint;
  NewPath: PChar; Flags: cint): cint; cdecl; external 'c' name 'linkat';
function WsmUnlinkAt(DirFD: cint; Path: PChar; Flags: cint): cint;
  cdecl; external 'c' name 'unlinkat';
{$ENDIF}

var
  CrcTable: array[0..255] of LongWord;

procedure InitCrc;
var
  I, K: Integer;
  C: LongWord;
begin
  for I := 0 to 255 do
  begin
    C := LongWord(I);
    for K := 1 to 8 do
      if (C and 1) <> 0 then
        C := (C shr 1) xor LongWord($EDB88320)
      else
        C := C shr 1;
    CrcTable[I] := C;
  end;
end;

function GptCrc32(const Data: TBytes; Offset, Count: SizeInt): LongWord;
var
  I: SizeInt;
begin
  Result := LongWord($FFFFFFFF);
  for I := Offset to Offset + Count - 1 do
    Result := CrcTable[(Result xor Data[I]) and $FF] xor (Result shr 8);
  Result := Result xor LongWord($FFFFFFFF);
end;

procedure PutLE16(var B: TBytes; Pos: SizeInt; V: Word);
begin
  B[Pos] := V and $FF;
  B[Pos + 1] := (V shr 8) and $FF;
end;

procedure PutLE32(var B: TBytes; Pos: SizeInt; V: LongWord);
var
  I: Integer;
begin
  for I := 0 to 3 do
    B[Pos + I] := (V shr (8 * I)) and $FF;
end;

procedure PutLE64(var B: TBytes; Pos: SizeInt; V: QWord);
var
  I: Integer;
begin
  for I := 0 to 7 do
    B[Pos + I] := (V shr (8 * I)) and $FF;
end;

function GetLE32(const B: TBytes; Pos: SizeInt): LongWord;
var
  I: Integer;
begin
  Result := 0;
  for I := 3 downto 0 do
    Result := (Result shl 8) or B[Pos + I];
end;

function GetLE64(const B: TBytes; Pos: SizeInt): QWord;
var
  I: Integer;
begin
  Result := 0;
  for I := 7 downto 0 do
    Result := (Result shl 8) or B[Pos + I];
end;

function HexVal(C: Char): Integer;
begin
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
  else
    Result := -1;
  end;
end;

{ Текстовий GUID -> 16 байтів на диску (три перші групи little-endian). }
function GuidToBytes(const S: string; out G: TBytes): Boolean;
var
  Flat: string;
  I, Hi, Lo: Integer;
  Plain: array[0..15] of Byte;
begin
  Result := False;
  SetLength(G, 16);
  if (Length(S) <> 36) or (S[9] <> '-') or (S[14] <> '-') or (S[19] <> '-') or
     (S[24] <> '-') then
    Exit;
  Flat := Copy(S, 1, 8) + Copy(S, 10, 4) + Copy(S, 15, 4) + Copy(S, 20, 4) +
    Copy(S, 25, 12);
  for I := 0 to 15 do
  begin
    Hi := HexVal(Flat[2 * I + 1]);
    Lo := HexVal(Flat[2 * I + 2]);
    if (Hi < 0) or (Lo < 0) then
      Exit;
    Plain[I] := Hi * 16 + Lo;
  end;
  G[0] := Plain[3]; G[1] := Plain[2]; G[2] := Plain[1]; G[3] := Plain[0];
  G[4] := Plain[5]; G[5] := Plain[4];
  G[6] := Plain[7]; G[7] := Plain[6];
  for I := 8 to 15 do
    G[I] := Plain[I];
  Result := True;
end;

function BytesToGuid(const B: TBytes; Pos: SizeInt): string;
const
  Hex = '0123456789ABCDEF';
  Order: array[0..15] of Byte = (3, 2, 1, 0, 5, 4, 7, 6, 8, 9, 10, 11, 12, 13, 14, 15);
var
  I: Integer;
  V: Byte;
begin
  Result := '';
  for I := 0 to 15 do
  begin
    V := B[Pos + Order[I]];
    Result := Result + Hex[(V shr 4) + 1] + Hex[(V and $F) + 1];
    if I in [3, 5, 7, 9] then
      Result := Result + '-';
  end;
end;

function IsZeroGuid(const S: string): Boolean;
begin
  Result := S = '00000000-0000-0000-0000-000000000000';
end;

function GptDerivedGuid(const Seed, Role: string): string;
var
  H: string;
  Variant: Integer;
begin
  H := UpperCase(Sha256String('wsm-gpt-guid-v1|' + Seed + '|' + Role));
  { версія 4 у 13-й цифрі, варіант 10xx у 17-й }
  Variant := (HexVal(H[17]) and 3) or 8;
  Result := Copy(H, 1, 8) + '-' + Copy(H, 9, 4) + '-4' + Copy(H, 14, 3) + '-' +
    Copy('0123456789ABCDEF', Variant + 1, 1) + Copy(H, 18, 3) + '-' +
    Copy(H, 21, 12);
end;

function GptPathRefusal(const Path: string): string;
var
  L: string;
begin
  Result := '';
  if Path = '' then
    Exit('порожній шлях');
  L := LowerCase(StringReplace(Path, '\', '/', [rfReplaceAll]));
  if (Copy(L, 1, 5) = '/dev/') or (L = '/dev') or (Copy(L, 1, 6) = '/proc/') or
     (Copy(L, 1, 5) = '/sys/') or (Copy(L, 1, 4) = '//./') or
     (Copy(L, 1, 4) = '//?/') then
    Exit('шлях веде до пристрою або службової ФС: пишемо лише у звичайні файли-образи');
end;

{$IFDEF LINUX}
{ Пишемо через відкритий дескриптор: короткий fpWrite не є повним записом. }
function WriteExact(FD: cint; const Data: TBytes; Offset, Count: SizeInt;
  out ErrorText: string): Boolean;
var
  Done, Written: SizeInt;
begin
  Result := False;
  ErrorText := '';
  if (Offset < 0) or (Count < 0) or (Offset > Length(Data)) or
     (Count > Length(Data) - Offset) then
  begin
    ErrorText := 'неправильний діапазон запису';
    Exit;
  end;
  Done := 0;
  while Done < Count do
  begin
    Written := fpWrite(FD, Data[Offset + Done], TSize(Count - Done));
    if Written <= 0 then
    begin
      ErrorText := 'fpWrite не завершив запис, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    Inc(Done, Written);
  end;
  Result := True;
end;

{ Читаємо з того самого дескриптора, тип якого перевірено через fstat. }
function ReadExact(FD: cint; var Data: TBytes; Count: SizeInt;
  out ErrorText: string): Boolean;
var
  Done, ReadCount: SizeInt;
begin
  Result := False;
  ErrorText := '';
  if (Count < 0) or (Count > Length(Data)) then
  begin
    ErrorText := 'неправильний діапазон читання';
    Exit;
  end;
  Done := 0;
  while Done < Count do
  begin
    ReadCount := fpRead(FD, Data[Done], TSize(Count - Done));
    if ReadCount <= 0 then
    begin
      ErrorText := 'fpRead не завершив читання, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    Inc(Done, ReadCount);
  end;
  Result := True;
end;
{$ENDIF}

function ValidName(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (Length(S) >= 1) and (Length(S) <= GptMaxNameChars);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) > 126) then
      Exit(False);
end;

function GptDefaultLayout(SizeBytes: Int64; EspMib: Integer; const Seed: string;
  out Entries: TGptEntries; out Err: string): Boolean;
var
  Total, EspSectors, BazarFirst: QWord;
begin
  Result := False;
  Err := '';
  SetLength(Entries, 0);
  if (SizeBytes < GptMinImageBytes) or (SizeBytes > GptMaxImageBytes) or
     ((SizeBytes mod GptSectorSize) <> 0) then
  begin
    Err := 'розмір образу має бути кратним 512 і в межах 64 МіБ..1 ТіБ';
    Exit;
  end;
  if (EspMib < 16) or (EspMib > 4096) then
  begin
    Err := 'розмір ESP має бути 16..4096 МіБ';
    Exit;
  end;
  Total := QWord(SizeBytes) div GptSectorSize;
  EspSectors := QWord(EspMib) * 2048;
  BazarFirst := GptAlignSectors + EspSectors;
  if BazarFirst + GptAlignSectors > Total - GptTailSectors then
  begin
    Err := 'образ закороткий для ESP і розділу /bazar';
    Exit;
  end;
  SetLength(Entries, 2);
  Entries[0].TypeGuid := GuidEsp;
  Entries[0].UniqueGuid := GptDerivedGuid(Seed, 'esp');
  Entries[0].FirstLba := GptAlignSectors;
  Entries[0].LastLba := BazarFirst - 1;
  Entries[0].Name := 'wsm-esp';
  Entries[1].TypeGuid := GuidLinuxData;
  Entries[1].UniqueGuid := GptDerivedGuid(Seed, 'bazar');
  Entries[1].FirstLba := BazarFirst;
  Entries[1].LastLba := Total - GptTailSectors - 1;
  Entries[1].Name := 'wsm-bazar';
  Result := True;
end;

function GptValidateEntries(TotalSectors: QWord; const Entries: TGptEntries;
  out Err: string): Boolean;
var
  I, J: Integer;
  FirstUsable, LastUsable: QWord;
  G: TBytes;
begin
  Result := False;
  Err := '';
  if TotalSectors < GptHeadSectors + GptTailSectors + 1 then
  begin
    Err := 'образ закороткий для GPT';
    Exit;
  end;
  FirstUsable := GptHeadSectors;
  LastUsable := TotalSectors - GptTailSectors - 1;
  if (Length(Entries) < 1) or (Length(Entries) > GptEntryCount) then
  begin
    Err := 'кількість записів має бути 1..128';
    Exit;
  end;
  for I := 0 to High(Entries) do
  begin
    if not ValidName(Entries[I].Name) then
    begin
      Err := Format('запис %d: ім''я має бути 1..36 друкованих ASCII-символів', [I + 1]);
      Exit;
    end;
    if (not GuidToBytes(Entries[I].TypeGuid, G)) or IsZeroGuid(Entries[I].TypeGuid) then
    begin
      Err := Format('запис %d: некоректний або нульовий GUID типу', [I + 1]);
      Exit;
    end;
    if (not GuidToBytes(Entries[I].UniqueGuid, G)) or IsZeroGuid(Entries[I].UniqueGuid) then
    begin
      Err := Format('запис %d: некоректний або нульовий унікальний GUID', [I + 1]);
      Exit;
    end;
    if (Entries[I].FirstLba mod GptAlignSectors) <> 0 then
    begin
      Err := Format('запис %d: початок не вирівняно на 1 МіБ', [I + 1]);
      Exit;
    end;
    if (Entries[I].FirstLba < FirstUsable) or (Entries[I].LastLba > LastUsable) or
       (Entries[I].LastLba < Entries[I].FirstLba) then
    begin
      Err := Format('запис %d: межі поза корисною областю', [I + 1]);
      Exit;
    end;
    for J := 0 to I - 1 do
    begin
      if SameText(Entries[I].UniqueGuid, Entries[J].UniqueGuid) then
      begin
        Err := Format('записи %d і %d мають однаковий унікальний GUID', [J + 1, I + 1]);
        Exit;
      end;
      if (Entries[I].FirstLba <= Entries[J].LastLba) and
         (Entries[J].FirstLba <= Entries[I].LastLba) then
      begin
        Err := Format('записи %d і %d перекриваються', [J + 1, I + 1]);
        Exit;
      end;
    end;
  end;
  Result := True;
end;

procedure RenderHeader(var Buf: TBytes; Base: SizeInt; MyLba, AltLba, FirstUsable,
  LastUsable, EntriesLba: QWord; const DiskGuid: TBytes; TableCrc: LongWord);
var
  I: Integer;
begin
  for I := 0 to GptSectorSize - 1 do
    Buf[Base + I] := 0;
  Buf[Base + 0] := Ord('E'); Buf[Base + 1] := Ord('F'); Buf[Base + 2] := Ord('I');
  Buf[Base + 3] := Ord(' '); Buf[Base + 4] := Ord('P'); Buf[Base + 5] := Ord('A');
  Buf[Base + 6] := Ord('R'); Buf[Base + 7] := Ord('T');
  PutLE32(Buf, Base + 8, $00010000);
  PutLE32(Buf, Base + 12, 92);
  PutLE64(Buf, Base + 24, MyLba);
  PutLE64(Buf, Base + 32, AltLba);
  PutLE64(Buf, Base + 40, FirstUsable);
  PutLE64(Buf, Base + 48, LastUsable);
  for I := 0 to 15 do
    Buf[Base + 56 + I] := DiskGuid[I];
  PutLE64(Buf, Base + 72, EntriesLba);
  PutLE32(Buf, Base + 80, GptEntryCount);
  PutLE32(Buf, Base + 84, GptEntrySize);
  PutLE32(Buf, Base + 88, TableCrc);
  PutLE32(Buf, Base + 16, GptCrc32(Buf, Base, 92));
end;

procedure GptBuildTables(TotalSectors: QWord; const DiskGuid: string;
  const Entries: TGptEntries; out Head, Tail: TBytes);
var
  Table, G, DG: TBytes;
  I, K: Integer;
  Off: SizeInt;
  TableCrc: LongWord;
  Last: QWord;
  Mbr: SizeInt;
begin
  SetLength(Head, GptHeadSectors * GptSectorSize);
  SetLength(Tail, GptTailSectors * GptSectorSize);
  FillChar(Head[0], Length(Head), 0);
  FillChar(Tail[0], Length(Tail), 0);
  SetLength(Table, GptTableSectors * GptSectorSize);
  FillChar(Table[0], Length(Table), 0);
  for I := 0 to High(Entries) do
  begin
    Off := I * GptEntrySize;
    GuidToBytes(Entries[I].TypeGuid, G);
    for K := 0 to 15 do
      Table[Off + K] := G[K];
    GuidToBytes(Entries[I].UniqueGuid, G);
    for K := 0 to 15 do
      Table[Off + 16 + K] := G[K];
    PutLE64(Table, Off + 32, Entries[I].FirstLba);
    PutLE64(Table, Off + 40, Entries[I].LastLba);
    for K := 1 to Length(Entries[I].Name) do
      PutLE16(Table, Off + 56 + (K - 1) * 2, Ord(Entries[I].Name[K]));
  end;
  TableCrc := GptCrc32(Table, 0, Length(Table));
  GuidToBytes(DiskGuid, DG);

  { Захисний MBR: один розділ типу EE на весь диск (до межі 32 біт). }
  Mbr := 446;
  Head[Mbr + 0] := 0;
  Head[Mbr + 1] := 0; Head[Mbr + 2] := 2; Head[Mbr + 3] := 0;
  Head[Mbr + 4] := $EE;
  Head[Mbr + 5] := $FF; Head[Mbr + 6] := $FF; Head[Mbr + 7] := $FF;
  PutLE32(Head, Mbr + 8, 1);
  if TotalSectors - 1 > $FFFFFFFF then
    PutLE32(Head, Mbr + 12, $FFFFFFFF)
  else
    PutLE32(Head, Mbr + 12, LongWord(TotalSectors - 1));
  Head[510] := $55;
  Head[511] := $AA;

  Last := TotalSectors - GptTailSectors - 1;
  RenderHeader(Head, GptSectorSize, 1, TotalSectors - 1, GptHeadSectors, Last,
    2, DG, TableCrc);
  for I := 0 to Length(Table) - 1 do
    Head[2 * GptSectorSize + I] := Table[I];

  for I := 0 to Length(Table) - 1 do
    Tail[I] := Table[I];
  RenderHeader(Tail, GptTableSectors * GptSectorSize, TotalSectors - 1, 1,
    GptHeadSectors, Last, TotalSectors - GptTailSectors, DG, TableCrc);
end;

function GptWriteImage(const Path: string; SizeBytes: Int64; const Seed: string;
  const Entries: TGptEntries; out Err: string): Boolean;
var
  PartialDir, PartialFile, Dir: string;
  Total: QWord;
  Head, Tail: TBytes;
{$IFDEF LINUX}
  FD: cint;
  St: Stat;
  StageCreated: Boolean;
  ErrorText: string;
{$ENDIF}
begin
  Result := False;
  Err := GptPathRefusal(Path);
  if Err <> '' then
    Exit;
  if (SizeBytes < GptMinImageBytes) or (SizeBytes > GptMaxImageBytes) or
     ((SizeBytes mod GptSectorSize) <> 0) then
  begin
    Err := 'розмір образу має бути кратним 512 і в межах 64 МіБ..1 ТіБ';
    Exit;
  end;
  Total := QWord(SizeBytes) div GptSectorSize;
  if not GptValidateEntries(Total, Entries, Err) then
    Exit;
  Dir := ExtractFileDir(ExpandFileName(Path));
  if not DirectoryExists(Dir) then
  begin
    Err := 'каталог призначення не існує: ' + Dir;
    Exit;
  end;

{$IFDEF LINUX}
  { 0700 не дає іншому UID замінити файл у staging; 0600 закриває його вміст. }
  PartialDir := Path + '.partial';
  PartialFile := IncludeTrailingPathDelimiter(PartialDir) + 'image';
  if fpMkdir(PChar(PartialDir), TMode($1C0)) <> 0 then
  begin
    Err := 'не вдалося атомарно створити приватну теку ' + PartialDir +
      ', errno=' + IntToStr(fpGetErrno);
    Exit;
  end;
  StageCreated := True;
  FD := -1;
  try
    GptBuildTables(Total, GptDerivedGuid(Seed, 'disk'), Entries, Head, Tail);

    FD := fpOpen(PChar(PartialFile),
      O_WRONLY or O_CREAT or O_EXCL or O_NOFOLLOW or O_SYNC, TMode($180));
    if FD < 0 then
    begin
      Err := 'не вдалося ексклюзивно відкрити тимчасовий файл, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    if fpFStat(FD, St) <> 0 then
    begin
      Err := 'fstat тимчасового файла не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if (not fpS_ISREG(St.st_mode)) or (St.st_nlink <> 1) then
    begin
      Err := 'тимчасовий дескриптор не є новим звичайним файлом';
      Exit;
    end;

    if not WriteExact(FD, Head, 0, Length(Head), ErrorText) then
    begin
      Err := 'запис заголовка: ' + ErrorText;
      Exit;
    end;
    if fpLSeek(FD, TOff(SizeBytes - Length(Tail)), SEEK_SET) < 0 then
    begin
      Err := 'перехід до резервної GPT не вдався, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    if not WriteExact(FD, Tail, 0, Length(Tail), ErrorText) then
    begin
      Err := 'запис резервної GPT: ' + ErrorText;
      Exit;
    end;

    if fpClose(FD) <> 0 then
    begin
      FD := -1;
      Err := 'закриття образу не вдалося, errno=' + IntToStr(fpGetErrno);
      Exit;
    end;
    FD := -1;

    { link(2) атомарно відмовляє з EEXIST, якщо кінцеве ім'я вже зайняте. }
    if fpLink(PChar(PartialFile), PChar(Path)) <> 0 then
    begin
      Err := 'не вдалося атомарно оприлюднити образ без заміни цілі, errno=' +
        IntToStr(fpGetErrno);
      Exit;
    end;
    Result := True;
    Err := '';
  finally
    if FD >= 0 then
      fpClose(FD);
    if StageCreated then
    begin
      fpUnlink(PChar(PartialFile));
      fpRmdir(PChar(PartialDir));
    end;
  end;
{$ELSE}
  Err := 'безпечний запис образу поки підтримується лише на Linux';
{$ENDIF}
end;

function GptVerifyImage(const Path: string; out Summary: TGptSummary;
  out Err: string): Boolean;
var
{$IFDEF LINUX}
  FD: cint;
  St: Stat;
  ErrorText: string;
{$ENDIF}
  Size: Int64;
  Total: QWord;
  Head, Tail, Hdr, Table, BTable, BHdr: TBytes;
  Stored, Calc: LongWord;
  I, K: Integer;
  Off: SizeInt;
  E: TGptEntry;
  Ch: Word;
  Zeros: Boolean;

  function Fail(const Msg: string): Boolean;
  begin
    Err := Msg;
    Result := False;
  end;

  function CheckHeader(const B: TBytes; Base: SizeInt; ExpectMy, ExpectAlt,
    ExpectEntries: QWord; const What: string): Boolean;
  var
    Copy0: TBytes;
    J: Integer;
  begin
    Result := False;
    if not ((B[Base] = Ord('E')) and (B[Base + 1] = Ord('F')) and (B[Base + 2] = Ord('I')) and
       (B[Base + 3] = Ord(' ')) and (B[Base + 4] = Ord('P')) and (B[Base + 5] = Ord('A')) and
       (B[Base + 6] = Ord('R')) and (B[Base + 7] = Ord('T'))) then
      Exit(Fail(What + ': немає підпису EFI PART'));
    if GetLE32(B, Base + 8) <> $00010000 then
      Exit(Fail(What + ': непідтримувана ревізія'));
    if GetLE32(B, Base + 12) <> 92 then
      Exit(Fail(What + ': розмір заголовка не 92'));
    SetLength(Copy0, 92);
    for J := 0 to 91 do
      Copy0[J] := B[Base + J];
    Stored := GetLE32(Copy0, 16);
    PutLE32(Copy0, 16, 0);
    if GptCrc32(Copy0, 0, 92) <> Stored then
      Exit(Fail(What + ': CRC заголовка не збігається'));
    if GetLE32(B, Base + 20) <> 0 then
      Exit(Fail(What + ': зарезервоване поле не нульове'));
    if (GetLE64(B, Base + 24) <> ExpectMy) or (GetLE64(B, Base + 32) <> ExpectAlt) then
      Exit(Fail(What + ': MyLBA/AlternateLBA не відповідають розміру образу'));
    if (GetLE64(B, Base + 40) <> GptHeadSectors) or
       (GetLE64(B, Base + 48) <> Total - GptTailSectors - 1) then
      Exit(Fail(What + ': корисна область не відповідає розміру образу'));
    if GetLE64(B, Base + 72) <> ExpectEntries then
      Exit(Fail(What + ': PartitionEntryLBA не на очікуваному місці'));
    if (GetLE32(B, Base + 80) <> GptEntryCount) or (GetLE32(B, Base + 84) <> GptEntrySize) then
      Exit(Fail(What + ': нестандартні число або розмір записів'));
    Result := True;
  end;

begin
  Result := False;
  Err := GptPathRefusal(Path);
  Summary.DiskGuid := '';
  Summary.TotalSectors := 0;
  SetLength(Summary.Entries, 0);
  if Err <> '' then
    Exit;
{$IFDEF LINUX}
  { O_NOFOLLOW зупиняє symlink; O_NONBLOCK не дає зависнути на FIFO.
    Тип перевіряється на тому самому дескрипторі, з якого читаємо. }
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
    Exit(Fail('не вдалося безпечно відкрити файл, errno=' + IntToStr(fpGetErrno)));
  try
    if fpFStat(FD, St) <> 0 then
      Exit(Fail('fstat вхідного файла не вдався, errno=' + IntToStr(fpGetErrno)));
    if not fpS_ISREG(St.st_mode) then
      Exit(Fail('вхідний дескриптор не є звичайним файлом'));
    Size := Int64(St.st_size);
    if (Size < (GptHeadSectors + GptTailSectors + 1) * GptSectorSize) or
       ((Size mod GptSectorSize) <> 0) then
      Exit(Fail('розмір образу некратний 512 або закороткий'));
    Total := QWord(Size) div GptSectorSize;
    SetLength(Head, GptHeadSectors * GptSectorSize);
    SetLength(Tail, GptTailSectors * GptSectorSize);
    if fpLSeek(FD, 0, SEEK_SET) < 0 then
      Exit(Fail('перехід до початку образу не вдався, errno=' + IntToStr(fpGetErrno)));
    if not ReadExact(FD, Head, Length(Head), ErrorText) then
      Exit(Fail('читання початку образу: ' + ErrorText));
    if fpLSeek(FD, TOff(Size - Length(Tail)), SEEK_SET) < 0 then
      Exit(Fail('перехід до резервної GPT не вдався, errno=' + IntToStr(fpGetErrno)));
    if not ReadExact(FD, Tail, Length(Tail), ErrorText) then
      Exit(Fail('читання резервної GPT: ' + ErrorText));
  finally
    fpClose(FD);
  end;
{$ELSE}
  Exit(Fail('безпечне читання образу поки підтримується лише на Linux'));
{$ENDIF}
  Summary.TotalSectors := Total;

  if (Head[510] <> $55) or (Head[511] <> $AA) then
    Exit(Fail('захисний MBR: немає підпису 55AA'));
  if (Head[446 + 4] <> $EE) or (GetLE32(Head, 446 + 8) <> 1) then
    Exit(Fail('захисний MBR: перший запис не типу EE з LBA 1'));
  if Total - 1 > $FFFFFFFF then
    Calc := $FFFFFFFF
  else
    Calc := LongWord(Total - 1);
  if GetLE32(Head, 446 + 12) <> Calc then
    Exit(Fail('захисний MBR: розмір не покриває диск'));
  for I := 446 + 16 to 509 do
    if Head[I] <> 0 then
      Exit(Fail('захисний MBR: зайві розділи'));
  for I := 0 to 445 do
    if Head[I] <> 0 then
      Exit(Fail('захисний MBR: ненульовий завантажувальний код'));

  if not CheckHeader(Head, GptSectorSize, 1, Total - 1, 2, 'основний заголовок') then
    Exit;
  if not CheckHeader(Tail, GptTableSectors * GptSectorSize, Total - 1, 1,
    Total - GptTailSectors, 'резервний заголовок') then
    Exit;

  SetLength(Table, GptTableSectors * GptSectorSize);
  SetLength(BTable, GptTableSectors * GptSectorSize);
  for I := 0 to Length(Table) - 1 do
  begin
    Table[I] := Head[2 * GptSectorSize + I];
    BTable[I] := Tail[I];
  end;
  if GptCrc32(Table, 0, Length(Table)) <> GetLE32(Head, GptSectorSize + 88) then
    Exit(Fail('основна таблиця: CRC не збігається'));
  if GptCrc32(BTable, 0, Length(BTable)) <> GetLE32(Tail, GptTableSectors * GptSectorSize + 88) then
    Exit(Fail('резервна таблиця: CRC не збігається'));
  for I := 0 to Length(Table) - 1 do
    if Table[I] <> BTable[I] then
      Exit(Fail('основна й резервна таблиці різні'));
  SetLength(Hdr, 16);
  SetLength(BHdr, 16);
  for I := 0 to 15 do
  begin
    Hdr[I] := Head[GptSectorSize + 56 + I];
    BHdr[I] := Tail[GptTableSectors * GptSectorSize + 56 + I];
    if Hdr[I] <> BHdr[I] then
      Exit(Fail('GUID диска в основному й резервному заголовках різні'));
  end;
  Summary.DiskGuid := BytesToGuid(Hdr, 0);
  Summary.FirstUsable := GptHeadSectors;
  Summary.LastUsable := Total - GptTailSectors - 1;
  if IsZeroGuid(Summary.DiskGuid) then
    Exit(Fail('GUID диска нульовий'));

  for I := 0 to GptEntryCount - 1 do
  begin
    Off := I * GptEntrySize;
    Zeros := True;
    for K := 0 to 15 do
      if Table[Off + K] <> 0 then
        Zeros := False;
    if Zeros then
    begin
      for K := 0 to GptEntrySize - 1 do
        if Table[Off + K] <> 0 then
          Exit(Fail(Format('запис %d: порожній тип, але ненульові дані', [I + 1])));
      Continue;
    end;
    E.TypeGuid := BytesToGuid(Table, Off);
    E.UniqueGuid := BytesToGuid(Table, Off + 16);
    E.FirstLba := GetLE64(Table, Off + 32);
    E.LastLba := GetLE64(Table, Off + 40);
    E.Name := '';
    for K := 0 to GptMaxNameChars - 1 do
    begin
      Ch := Table[Off + 56 + K * 2] or (Word(Table[Off + 57 + K * 2]) shl 8);
      if Ch = 0 then
        Break;
      if (Ch >= 32) and (Ch <= 126) then
        E.Name := E.Name + Chr(Ch)
      else
        E.Name := E.Name + '?';
    end;
    SetLength(Summary.Entries, Length(Summary.Entries) + 1);
    Summary.Entries[High(Summary.Entries)] := E;
  end;
  if Length(Summary.Entries) = 0 then
    Exit(Fail('таблиця не містить розділів'));
  for I := 0 to High(Summary.Entries) do
  begin
    E := Summary.Entries[I];
    if IsZeroGuid(E.UniqueGuid) then
      Exit(Fail(Format('запис %d: нульовий унікальний GUID', [I + 1])));
    if (E.FirstLba < Summary.FirstUsable) or (E.LastLba > Summary.LastUsable) or
       (E.LastLba < E.FirstLba) then
      Exit(Fail(Format('запис %d: межі поза корисною областю', [I + 1])));
    for K := 0 to I - 1 do
    begin
      if SameText(E.UniqueGuid, Summary.Entries[K].UniqueGuid) then
        Exit(Fail(Format('записи %d і %d мають однаковий унікальний GUID', [K + 1, I + 1])));
      if (E.FirstLba <= Summary.Entries[K].LastLba) and
         (Summary.Entries[K].FirstLba <= E.LastLba) then
        Exit(Fail(Format('записи %d і %d перекриваються', [K + 1, I + 1])));
    end;
  end;
  Err := '';
  Result := True;
end;

begin
  InitCrc;
end.
