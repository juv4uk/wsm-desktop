{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Запис і перевірка GPT у ФАЙЛ-ОБРАЗІ (#1653, зріз 1).

  Межа безпеки: модуль ніколи не відкриває блочний пристрій. Шлях під /dev,
  /proc, /sys, \\.\ відхиляється до будь-якого відкриття; ціль мусить не
  існувати (навіть як битий символьний зв'язок), бо перезапис не підтримується.
  Образ спершу пишеться в <шлях>.partial і лише повністю готовий перейменовується
  на шлях: напівготового образу під справжнім іменем не буває.

  Що пишеться: захисний MBR, основна й резервна таблиці GPT (128 записів по 128
  байтів), CRC32 заголовків і таблиць. Решта образу розріджена (нулі). ФС усередині
  розділів сюди не входить: форматування ESP і розділу /bazar окремі зрізи, а
  вибір ФС для /bazar лишається за #1328. Розділ /bazar тут має тип "Linux
  filesystem data", власного GUID типу ми не вигадуємо.

  Відтворюваність: усі GUID виводяться з SHA-256 від (Seed, роль), тому ті самі
  входи дають побайтово той самий образ.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
function GptDefaultLayout(SizeBytes: Int64; EspMib: LongInt; const Seed: string;
  var Entries: TGptEntries; var Err: string): Boolean;

{ Перевіряє записи без запису на диск. }
function GptValidateEntries(TotalSectors: QWord; const Entries: TGptEntries;
  var Err: string): Boolean;

{ Сирий складальник таблиць без перевірки записів (для самотесту й writer-а).
  Head = перші 34 сектори, Tail = останні 33. }
procedure GptBuildTables(TotalSectors: QWord; const DiskGuid: string;
  const Entries: TGptEntries; var Head, Tail: TBytes);

function GptWriteImage(const Path: string; SizeBytes: Int64; const Seed: string;
  const Entries: TGptEntries; var Err: string): Boolean;

function GptVerifyImage(const Path: string; var Summary: TGptSummary;
  var Err: string): Boolean;

implementation

uses
  bazar_sha256
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF}
  ;

var
  CrcTable: array[0..255] of LongWord;

procedure InitCrc;
var
  I, K: LongInt;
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
  GptCrc32 := LongWord($FFFFFFFF);
  for I := Offset to Offset + Count - 1 do
    GptCrc32 := CrcTable[(GptCrc32 xor Data[I]) and $FF] xor (GptCrc32 shr 8);
  GptCrc32 := GptCrc32 xor LongWord($FFFFFFFF);
end;

procedure PutLE16(var B: TBytes; Pos: SizeInt; V: Word);
begin
  B[Pos] := V and $FF;
  B[Pos + 1] := (V shr 8) and $FF;
end;

procedure PutLE32(var B: TBytes; Pos: SizeInt; V: LongWord);
var
  I: LongInt;
begin
  for I := 0 to 3 do
    B[Pos + I] := (V shr (8 * I)) and $FF;
end;

procedure PutLE64(var B: TBytes; Pos: SizeInt; V: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    B[Pos + I] := (V shr (8 * I)) and $FF;
end;

function GetLE32(const B: TBytes; Pos: SizeInt): LongWord;
var
  I: LongInt;
begin
  GetLE32 := 0;
  for I := 3 downto 0 do
    GetLE32 := (GetLE32 shl 8) or B[Pos + I];
end;

function GetLE64(const B: TBytes; Pos: SizeInt): QWord;
var
  I: LongInt;
begin
  GetLE64 := 0;
  for I := 7 downto 0 do
    GetLE64 := (GetLE64 shl 8) or B[Pos + I];
end;

function HexVal(C: Char): LongInt;
begin
  case C of
    '0'..'9': HexVal := Ord(C) - Ord('0');
    'A'..'F': HexVal := Ord(C) - Ord('A') + 10;
    'a'..'f': HexVal := Ord(C) - Ord('a') + 10;
  else
    HexVal := -1;
  end;
end;

{ Текстовий GUID -> 16 байтів на диску (три перші групи little-endian). }
function GuidToBytes(const S: string; var G: TBytes): Boolean;
var
  Flat: string;
  I, Hi, Lo: LongInt;
  Plain: array[0..15] of Byte;
begin
  GuidToBytes := False;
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
  GuidToBytes := True;
end;

function BytesToGuid(const B: TBytes; Pos: SizeInt): string;
const
  Hex = '0123456789ABCDEF';
  Order: array[0..15] of Byte = (3, 2, 1, 0, 5, 4, 7, 6, 8, 9, 10, 11, 12, 13, 14, 15);
var
  I: LongInt;
  V: Byte;
begin
  BytesToGuid := '';
  for I := 0 to 15 do
  begin
    V := B[Pos + Order[I]];
    BytesToGuid := BytesToGuid + Hex[(V shr 4) + 1] + Hex[(V and $F) + 1];
    if I in [3, 5, 7, 9] then
      BytesToGuid := BytesToGuid + '-';
  end;
end;

function IsZeroGuid(const S: string): Boolean;
begin
  IsZeroGuid := S = '00000000-0000-0000-0000-000000000000';
end;

function GptDerivedGuid(const Seed, Role: string): string;
var
  H: string;
  Variant: LongInt;
begin
  H := UpperCase(Sha256String('wsm-gpt-guid-v1|' + Seed + '|' + Role));
  { версія 4 у 13-й цифрі, варіант 10xx у 17-й }
  Variant := (HexVal(H[17]) and 3) or 8;
  GptDerivedGuid := Copy(H, 1, 8) + '-' + Copy(H, 9, 4) + '-4' + Copy(H, 14, 3) + '-' +
    Copy('0123456789ABCDEF', Variant + 1, 1) + Copy(H, 18, 3) + '-' +
    Copy(H, 21, 12);
end;

function GptPathRefusal(const Path: string): string;
var
  L: string;
begin
  GptPathRefusal := '';
  if Path = '' then
    begin GptPathRefusal := 'порожній шлях'; Exit; end;
  L := LowerCase(StringReplace(Path, '\', '/', [rfReplaceAll]));
  if (Copy(L, 1, 5) = '/dev/') or (L = '/dev') or (Copy(L, 1, 6) = '/proc/') or
     (Copy(L, 1, 5) = '/sys/') or (Copy(L, 1, 4) = '//./') or
     (Copy(L, 1, 4) = '//?/') then
    begin GptPathRefusal := 'шлях веде до пристрою або службової ФС: пишемо лише у звичайні файли-образи'; Exit; end;
end;

{ Існує будь-що під цим іменем (звичайний файл, тека, зв'язок, битий зв'язок). }
function PathOccupied(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  PathOccupied := fpLStat(PChar(Path), St) = 0;
end;
{$ELSE}
begin
  PathOccupied := FileExists(Path) or DirectoryExists(Path);
end;
{$ENDIF}

function IsRegularFile(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsRegularFile := (fpLStat(PChar(Path), St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  IsRegularFile := FileExists(Path) and not DirectoryExists(Path);
end;
{$ENDIF}

function ValidName(const S: string): Boolean;
var
  I: LongInt;
begin
  ValidName := (Length(S) >= 1) and (Length(S) <= GptMaxNameChars);
  if not ValidName then
    Exit;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) > 126) then
      begin ValidName := False; Exit; end;
end;

function GptDefaultLayout(SizeBytes: Int64; EspMib: LongInt; const Seed: string;
  var Entries: TGptEntries; var Err: string): Boolean;
var
  Total, EspSectors, BazarFirst: QWord;
begin
  GptDefaultLayout := False;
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
  GptDefaultLayout := True;
end;

function GptValidateEntries(TotalSectors: QWord; const Entries: TGptEntries;
  var Err: string): Boolean;
var
  I, J: LongInt;
  FirstUsable, LastUsable: QWord;
  G: TBytes;
begin
  GptValidateEntries := False;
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
  GptValidateEntries := True;
end;

procedure RenderHeader(var Buf: TBytes; Base: SizeInt; MyLba, AltLba, FirstUsable,
  LastUsable, EntriesLba: QWord; const DiskGuid: TBytes; TableCrc: LongWord);
var
  I: LongInt;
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
  const Entries: TGptEntries; var Head, Tail: TBytes);
var
  Table, G, DG: TBytes;
  I, K: LongInt;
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
  const Entries: TGptEntries; var Err: string): Boolean;
var
  Partial, Dir: string;
  Total: QWord;
  Head, Tail: TBytes;
  Handle: LongInt;
  Written, Done: Boolean;
begin
  GptWriteImage := False;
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
  Partial := Path + '.partial';
  if PathOccupied(Path) or PathOccupied(Partial) then
  begin
    Err := 'ціль або ' + Partial + ' уже існує: не перезаписую';
    Exit;
  end;
  Dir := ExtractFileDir(ExpandFileName(Path));
  if not DirectoryExists(Dir) then
  begin
    Err := 'каталог призначення не існує: ' + Dir;
    Exit;
  end;

  GptBuildTables(Total, GptDerivedGuid(Seed, 'disk'), Entries, Head, Tail);
  { Без try/except: FileCreate/FileWrite/FileSeek/FileClose повертають код
    замість винятку, тож помилка запису стає звичайною гілкою Err. Той самий
    порядок дій і той самий прибиральний крок: невдалий .partial видаляється. }
  Done := False;
  Handle := FileCreate(Partial);
  if Handle < 0 then
    Err := 'запис образу: не вдалося створити ' + Partial
  else
  begin
    Written := (FileWrite(Handle, Head[0], Length(Head)) = Length(Head)) and
      (FileSeek(Handle, SizeBytes - Length(Tail), fsFromBeginning) =
        SizeBytes - Length(Tail)) and
      (FileWrite(Handle, Tail[0], Length(Tail)) = Length(Tail));
    FileClose(Handle);
    if not Written then
      Err := 'запис образу: помилка запису ' + Partial
    else if not IsRegularFile(Partial) then
      Err := 'запис образу: створений файл не є звичайним'
    else if not RenameFile(Partial, Path) then
      Err := 'запис образу: не вдалося перейменувати ' + Partial
    else
      Done := True;
  end;
  if (not Done) and FileExists(Partial) then
    DeleteFile(Partial);
  GptWriteImage := Done;
end;

function GptVerifyImage(const Path: string; var Summary: TGptSummary;
  var Err: string): Boolean;
var
  F: TFileStream;
  Size: Int64;
  Total: QWord;
  Head, Tail, Hdr, Table, BTable, BHdr: TBytes;
  Stored, Calc: LongWord;
  I, K: LongInt;
  Off: SizeInt;
  E: TGptEntry;
  Ch: Word;
  Zeros: Boolean;

  function Fail(const Msg: string): Boolean;
  begin
    Err := Msg;
    Fail := False;
  end;

  function CheckHeader(const B: TBytes; Base: SizeInt; ExpectMy, ExpectAlt,
    ExpectEntries: QWord; const What: string): Boolean;
  var
    Copy0: TBytes;
    J: LongInt;
  begin
    CheckHeader := False;
    if not ((B[Base] = Ord('E')) and (B[Base + 1] = Ord('F')) and (B[Base + 2] = Ord('I')) and
       (B[Base + 3] = Ord(' ')) and (B[Base + 4] = Ord('P')) and (B[Base + 5] = Ord('A')) and
       (B[Base + 6] = Ord('R')) and (B[Base + 7] = Ord('T'))) then
      begin CheckHeader := Fail(What + ': немає підпису EFI PART'); Exit; end;
    if GetLE32(B, Base + 8) <> $00010000 then
      begin CheckHeader := Fail(What + ': непідтримувана ревізія'); Exit; end;
    if GetLE32(B, Base + 12) <> 92 then
      begin CheckHeader := Fail(What + ': розмір заголовка не 92'); Exit; end;
    SetLength(Copy0, 92);
    for J := 0 to 91 do
      Copy0[J] := B[Base + J];
    Stored := GetLE32(Copy0, 16);
    PutLE32(Copy0, 16, 0);
    if GptCrc32(Copy0, 0, 92) <> Stored then
      begin CheckHeader := Fail(What + ': CRC заголовка не збігається'); Exit; end;
    if GetLE32(B, Base + 20) <> 0 then
      begin CheckHeader := Fail(What + ': зарезервоване поле не нульове'); Exit; end;
    if (GetLE64(B, Base + 24) <> ExpectMy) or (GetLE64(B, Base + 32) <> ExpectAlt) then
      begin CheckHeader := Fail(What + ': MyLBA/AlternateLBA не відповідають розміру образу'); Exit; end;
    if (GetLE64(B, Base + 40) <> GptHeadSectors) or
       (GetLE64(B, Base + 48) <> Total - GptTailSectors - 1) then
      begin CheckHeader := Fail(What + ': корисна область не відповідає розміру образу'); Exit; end;
    if GetLE64(B, Base + 72) <> ExpectEntries then
      begin CheckHeader := Fail(What + ': PartitionEntryLBA не на очікуваному місці'); Exit; end;
    if (GetLE32(B, Base + 80) <> GptEntryCount) or (GetLE32(B, Base + 84) <> GptEntrySize) then
      begin CheckHeader := Fail(What + ': нестандартні число або розмір записів'); Exit; end;
    CheckHeader := True;
  end;

begin
  GptVerifyImage := False;
  Err := GptPathRefusal(Path);
  Summary.DiskGuid := '';
  Summary.TotalSectors := 0;
  SetLength(Summary.Entries, 0);
  if Err <> '' then
    Exit;
  if not IsRegularFile(Path) then
  begin
    Err := 'не звичайний файл: ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  Size := F.Size;
  if (Size < (GptHeadSectors + GptTailSectors + 1) * GptSectorSize) or
     ((Size mod GptSectorSize) <> 0) then
  begin
    F.Free;
    GptVerifyImage := Fail('розмір образу некратний 512 або закороткий');
    Exit;
  end;
  Total := QWord(Size) div GptSectorSize;
  SetLength(Head, GptHeadSectors * GptSectorSize);
  SetLength(Tail, GptTailSectors * GptSectorSize);
  F.ReadBuffer(Head[0], Length(Head));
  F.Seek(Size - Length(Tail), soBeginning);
  F.ReadBuffer(Tail[0], Length(Tail));
  F.Free;
  Summary.TotalSectors := Total;

  if (Head[510] <> $55) or (Head[511] <> $AA) then
    begin GptVerifyImage := Fail('захисний MBR: немає підпису 55AA'); Exit; end;
  if (Head[446 + 4] <> $EE) or (GetLE32(Head, 446 + 8) <> 1) then
    begin GptVerifyImage := Fail('захисний MBR: перший запис не типу EE з LBA 1'); Exit; end;
  if Total - 1 > $FFFFFFFF then
    Calc := $FFFFFFFF
  else
    Calc := LongWord(Total - 1);
  if GetLE32(Head, 446 + 12) <> Calc then
    begin GptVerifyImage := Fail('захисний MBR: розмір не покриває диск'); Exit; end;
  for I := 446 + 16 to 509 do
    if Head[I] <> 0 then
      begin GptVerifyImage := Fail('захисний MBR: зайві розділи'); Exit; end;
  for I := 0 to 445 do
    if Head[I] <> 0 then
      begin GptVerifyImage := Fail('захисний MBR: ненульовий завантажувальний код'); Exit; end;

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
    begin GptVerifyImage := Fail('основна таблиця: CRC не збігається'); Exit; end;
  if GptCrc32(BTable, 0, Length(BTable)) <> GetLE32(Tail, GptTableSectors * GptSectorSize + 88) then
    begin GptVerifyImage := Fail('резервна таблиця: CRC не збігається'); Exit; end;
  for I := 0 to Length(Table) - 1 do
    if Table[I] <> BTable[I] then
      begin GptVerifyImage := Fail('основна й резервна таблиці різні'); Exit; end;
  SetLength(Hdr, 16);
  SetLength(BHdr, 16);
  for I := 0 to 15 do
  begin
    Hdr[I] := Head[GptSectorSize + 56 + I];
    BHdr[I] := Tail[GptTableSectors * GptSectorSize + 56 + I];
    if Hdr[I] <> BHdr[I] then
      begin GptVerifyImage := Fail('GUID диска в основному й резервному заголовках різні'); Exit; end;
  end;
  Summary.DiskGuid := BytesToGuid(Hdr, 0);
  Summary.FirstUsable := GptHeadSectors;
  Summary.LastUsable := Total - GptTailSectors - 1;
  if IsZeroGuid(Summary.DiskGuid) then
    begin GptVerifyImage := Fail('GUID диска нульовий'); Exit; end;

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
          begin GptVerifyImage := Fail(Format('запис %d: порожній тип, але ненульові дані', [I + 1])); Exit; end;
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
    begin GptVerifyImage := Fail('таблиця не містить розділів'); Exit; end;
  for I := 0 to High(Summary.Entries) do
  begin
    E := Summary.Entries[I];
    if IsZeroGuid(E.UniqueGuid) then
      begin GptVerifyImage := Fail(Format('запис %d: нульовий унікальний GUID', [I + 1])); Exit; end;
    if (E.FirstLba < Summary.FirstUsable) or (E.LastLba > Summary.LastUsable) or
       (E.LastLba < E.FirstLba) then
      begin GptVerifyImage := Fail(Format('запис %d: межі поза корисною областю', [I + 1])); Exit; end;
    for K := 0 to I - 1 do
    begin
      if SameText(E.UniqueGuid, Summary.Entries[K].UniqueGuid) then
        begin GptVerifyImage := Fail(Format('записи %d і %d мають однаковий унікальний GUID', [K + 1, I + 1])); Exit; end;
      if (E.FirstLba <= Summary.Entries[K].LastLba) and
         (Summary.Entries[K].FirstLba <= E.LastLba) then
        begin GptVerifyImage := Fail(Format('записи %d і %d перекриваються', [K + 1, I + 1])); Exit; end;
    end;
  end;
  Err := '';
  GptVerifyImage := True;
end;

begin
  InitCrc;
end.
