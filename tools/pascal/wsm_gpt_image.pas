{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Запис ╕ перев╕рка GPT у ФАЙЛ-ОБРАЗ╤ (#1653, зр╕з 1).

  Межа безпеки: модуль н╕коли не в╕дкрива╓ блочний пристр╕й. Шлях п╕д /dev,
  /proc, /sys, \\.\ в╕дхиля╓ться до будь-якого в╕дкриття; ц╕ль мусить не
  ╕снувати (нав╕ть як битий символьний зв'язок), бо перезапис не п╕дтриму╓ться.
  Образ спершу пишеться в <шлях>.partial ╕ лише повн╕стю готовий перейменову╓ться
  на шлях: нап╕вготового образу п╕д справжн╕м ╕менем не бува╓.

  Що пишеться: захисний MBR, основна й резервна таблиц╕ GPT (128 запис╕в по 128
  байт╕в), CRC32 заголовк╕в ╕ таблиць. Решта образу розр╕джена (нул╕). ФС усередин╕
  розд╕л╕в сюди не входить: форматування ESP ╕ розд╕лу /bazar окрем╕ зр╕зи, а
  виб╕р ФС для /bazar лиша╓ться за #1328. Розд╕л /bazar тут ма╓ тип "Linux
  filesystem data", власного GUID типу ми не вигаду╓мо.

  В╕дтворюван╕сть: ус╕ GUID виводяться з SHA-256 в╕д (Seed, роль), тому т╕ сам╕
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
  GptAlignSectors = 2048;          { 1 М╕Б }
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

{ '' якщо шлях можна використати; ╕накше причина в╕дмови. Н╕чого не в╕дкрива╓. }
function GptPathRefusal(const Path: string): string;

{ Детерм╕нований GUID (верс╕я 4, вар╕ант RFC 4122) з Seed ╕ рол╕. }
function GptDerivedGuid(const Seed, Role: string): string;

{ ESP на першому М╕Б ╕ розд╕л /bazar в╕д к╕нця ESP до останнього корисного LBA. }
function GptDefaultLayout(SizeBytes: Int64; EspMib: Integer; const Seed: string;
  out Entries: TGptEntries; out Err: string): Boolean;

{ Перев╕ря╓ записи без запису на диск. }
function GptValidateEntries(TotalSectors: QWord; const Entries: TGptEntries;
  out Err: string): Boolean;

{ Сирий складальник таблиць без перев╕рки запис╕в (для самотесту й writer-а).
  Head = перш╕ 34 сектори, Tail = останн╕ 33. }
procedure GptBuildTables(TotalSectors: QWord; const DiskGuid: string;
  const Entries: TGptEntries; out Head, Tail: TBytes);

function GptWriteImage(const Path: string; SizeBytes: Int64; const Seed: string;
  const Entries: TGptEntries; out Err: string): Boolean;

function GptVerifyImage(const Path: string; out Summary: TGptSummary;
  out Err: string): Boolean;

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

{ Текстовий GUID -> 16 байт╕в на диску (три перш╕ групи little-endian). }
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
  { верс╕я 4 у 13-й цифр╕, вар╕ант 10xx у 17-й }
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
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'');
  L := LowerCase(StringReplace(Path, '\', '/', [rfReplaceAll]));
  if (Copy(L, 1, 5) = '/dev/') or (L = '/dev') or (Copy(L, 1, 6) = '/proc/') or
     (Copy(L, 1, 5) = '/sys/') or (Copy(L, 1, 4) = '//./') or
     (Copy(L, 1, 4) = '//?/') then
    Exit(#$DB#$CC#$D1#$C8' '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$C1#$C2#$CF' '#$D3#$CC#$D5#$D6#$C2#$CF#$D7#$CF#$A7' '#$E6#$F3': '#$D0#$C9#$DB#$C5#$CD#$CF' '#$CC#$C9#$DB#$C5' '#$D5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$A6' '#$C6#$C1#$CA#$CC#$C9'-'#$CF#$C2#$D2#$C1#$DA#$C9'');
end;

{ ╤сну╓ будь-що п╕д цим ╕менем (звичайний файл, тека, зв'язок, битий зв'язок). }
function PathOccupied(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := fpLStat(PChar(Path), St) = 0;
end;
{$ELSE}
begin
  Result := FileExists(Path) or DirectoryExists(Path);
end;
{$ENDIF}

function IsRegularFile(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpLStat(PChar(Path), St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  Result := FileExists(Path) and not DirectoryExists(Path);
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
    Err := #$D2#$CF#$DA#$CD#$A6#$D2' '#$CF#$C2#$D2#$C1#$DA#$D5' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$CB#$D2#$C1#$D4#$CE#$C9#$CD' 512 '#$A6' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 64 '#$ED#$A6#$E2'..1 '#$F4#$A6#$E2'';
    Exit;
  end;
  if (EspMib < 16) or (EspMib > 4096) then
  begin
    Err := #$D2#$CF#$DA#$CD#$A6#$D2' ESP '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' 16..4096 '#$ED#$A6#$E2'';
    Exit;
  end;
  Total := QWord(SizeBytes) div GptSectorSize;
  EspSectors := QWord(EspMib) * 2048;
  BazarFirst := GptAlignSectors + EspSectors;
  if BazarFirst + GptAlignSectors > Total - GptTailSectors then
  begin
    Err := #$CF#$C2#$D2#$C1#$DA' '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$C4#$CC#$D1' ESP '#$A6' '#$D2#$CF#$DA#$C4#$A6#$CC#$D5' /bazar';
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
    Err := #$CF#$C2#$D2#$C1#$DA' '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$C4#$CC#$D1' GPT';
    Exit;
  end;
  FirstUsable := GptHeadSectors;
  LastUsable := TotalSectors - GptTailSectors - 1;
  if (Length(Entries) < 1) or (Length(Entries) > GptEntryCount) then
  begin
    Err := #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' 1..128';
    Exit;
  end;
  for I := 0 to High(Entries) do
  begin
    if not ValidName(Entries[I].Name) then
    begin
      Err := Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$A6#$CD''''#$D1' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' 1..36 '#$C4#$D2#$D5#$CB#$CF#$D7#$C1#$CE#$C9#$C8' ASCII-'#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'', [I + 1]);
      Exit;
    end;
    if (not GuidToBytes(Entries[I].TypeGuid, G)) or IsZeroGuid(Entries[I].TypeGuid) then
    begin
      Err := Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C1#$C2#$CF' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' GUID '#$D4#$C9#$D0#$D5'', [I + 1]);
      Exit;
    end;
    if (not GuidToBytes(Entries[I].UniqueGuid, G)) or IsZeroGuid(Entries[I].UniqueGuid) then
    begin
      Err := Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C1#$C2#$CF' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$C9#$CA' GUID', [I + 1]);
      Exit;
    end;
    if (Entries[I].FirstLba mod GptAlignSectors) <> 0 then
    begin
      Err := Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$CF' '#$CE#$C1' 1 '#$ED#$A6#$E2'', [I + 1]);
      Exit;
    end;
    if (Entries[I].FirstLba < FirstUsable) or (Entries[I].LastLba > LastUsable) or
       (Entries[I].LastLba < Entries[I].FirstLba) then
    begin
      Err := Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$CD#$C5#$D6#$A6' '#$D0#$CF#$DA#$C1' '#$CB#$CF#$D2#$C9#$D3#$CE#$CF#$C0' '#$CF#$C2#$CC#$C1#$D3#$D4#$C0'', [I + 1]);
      Exit;
    end;
    for J := 0 to I - 1 do
    begin
      if SameText(Entries[I].UniqueGuid, Entries[J].UniqueGuid) then
      begin
        Err := Format(#$DA#$C1#$D0#$C9#$D3#$C9' %d '#$A6' %d '#$CD#$C1#$C0#$D4#$D8' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CA' '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$C9#$CA' GUID', [J + 1, I + 1]);
        Exit;
      end;
      if (Entries[I].FirstLba <= Entries[J].LastLba) and
         (Entries[J].FirstLba <= Entries[I].LastLba) then
      begin
        Err := Format(#$DA#$C1#$D0#$C9#$D3#$C9' %d '#$A6' %d '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1'', [J + 1, I + 1]);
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

  { Захисний MBR: один розд╕л типу EE на весь диск (до меж╕ 32 б╕т). }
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
  Partial, Dir: string;
  Total: QWord;
  Head, Tail: TBytes;
  F: TFileStream;
  Done: Boolean;
begin
  Result := False;
  Err := GptPathRefusal(Path);
  if Err <> '' then
    Exit;
  if (SizeBytes < GptMinImageBytes) or (SizeBytes > GptMaxImageBytes) or
     ((SizeBytes mod GptSectorSize) <> 0) then
  begin
    Err := #$D2#$CF#$DA#$CD#$A6#$D2' '#$CF#$C2#$D2#$C1#$DA#$D5' '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$CB#$D2#$C1#$D4#$CE#$C9#$CD' 512 '#$A6' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 64 '#$ED#$A6#$E2'..1 '#$F4#$A6#$E2'';
    Exit;
  end;
  Total := QWord(SizeBytes) div GptSectorSize;
  if not GptValidateEntries(Total, Entries, Err) then
    Exit;
  Partial := Path + '.partial';
  if PathOccupied(Path) or PathOccupied(Partial) then
  begin
    Err := #$C3#$A6#$CC#$D8' '#$C1#$C2#$CF' ' + Partial + ' '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4': '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$C0'';
    Exit;
  end;
  Dir := ExtractFileDir(ExpandFileName(Path));
  if not DirectoryExists(Dir) then
  begin
    Err := #$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$A6#$D3#$CE#$D5#$A4': ' + Dir;
    Exit;
  end;

  GptBuildTables(Total, GptDerivedGuid(Seed, 'disk'), Entries, Head, Tail);
  Done := False;
  F := nil;
  try
    try
      F := TFileStream.Create(Partial, fmCreate);
      F.WriteBuffer(Head[0], Length(Head));
      F.Seek(SizeBytes - Length(Tail), soBeginning);
      F.WriteBuffer(Tail[0], Length(Tail));
      F.Free;
      F := nil;
      if not IsRegularFile(Partial) then
        raise Exception.Create(#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$A4' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CD'');
      if not RenameFile(Partial, Path) then
        raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$D4#$C9' ' + Partial);
      Done := True;
    except
      on E: Exception do
        Err := #$DA#$C1#$D0#$C9#$D3' '#$CF#$C2#$D2#$C1#$DA#$D5': ' + E.Message;
    end;
  finally
    F.Free;
    if (not Done) and FileExists(Partial) then
      DeleteFile(Partial);
  end;
  Result := Done;
end;

function GptVerifyImage(const Path: string; out Summary: TGptSummary;
  out Err: string): Boolean;
var
  F: TFileStream;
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
      Exit(Fail(What + ': '#$CE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' EFI PART'));
    if GetLE32(B, Base + 8) <> $00010000 then
      Exit(Fail(What + ': '#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1' '#$D2#$C5#$D7#$A6#$DA#$A6#$D1''));
    if GetLE32(B, Base + 12) <> 92 then
      Exit(Fail(What + ': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C1' '#$CE#$C5' 92'));
    SetLength(Copy0, 92);
    for J := 0 to 91 do
      Copy0[J] := B[Base + J];
    Stored := GetLE32(Copy0, 16);
    PutLE32(Copy0, 16, 0);
    if GptCrc32(Copy0, 0, 92) <> Stored then
      Exit(Fail(What + ': CRC '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1''));
    if GetLE32(B, Base + 20) <> 0 then
      Exit(Fail(What + ': '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$C5' '#$D0#$CF#$CC#$C5' '#$CE#$C5' '#$CE#$D5#$CC#$D8#$CF#$D7#$C5''));
    if (GetLE64(B, Base + 24) <> ExpectMy) or (GetLE64(B, Base + 32) <> ExpectAlt) then
      Exit(Fail(What + ': MyLBA/AlternateLBA '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$C0#$D4#$D8' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5' '#$CF#$C2#$D2#$C1#$DA#$D5''));
    if (GetLE64(B, Base + 40) <> GptHeadSectors) or
       (GetLE64(B, Base + 48) <> Total - GptTailSectors - 1) then
      Exit(Fail(What + ': '#$CB#$CF#$D2#$C9#$D3#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CE#$C5' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5' '#$CF#$C2#$D2#$C1#$DA#$D5''));
    if GetLE64(B, Base + 72) <> ExpectEntries then
      Exit(Fail(What + ': PartitionEntryLBA '#$CE#$C5' '#$CE#$C1' '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$CF#$CD#$D5' '#$CD#$A6#$D3#$C3#$A6''));
    if (GetLE32(B, Base + 80) <> GptEntryCount) or (GetLE32(B, Base + 84) <> GptEntrySize) then
      Exit(Fail(What + ': '#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$A6' '#$DE#$C9#$D3#$CC#$CF' '#$C1#$C2#$CF' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7''));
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
  if not IsRegularFile(Path) then
  begin
    Err := #$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC': ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    Size := F.Size;
    if (Size < (GptHeadSectors + GptTailSectors + 1) * GptSectorSize) or
       ((Size mod GptSectorSize) <> 0) then
      Exit(Fail(#$D2#$CF#$DA#$CD#$A6#$D2' '#$CF#$C2#$D2#$C1#$DA#$D5' '#$CE#$C5#$CB#$D2#$C1#$D4#$CE#$C9#$CA' 512 '#$C1#$C2#$CF' '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA''));
    Total := QWord(Size) div GptSectorSize;
    SetLength(Head, GptHeadSectors * GptSectorSize);
    SetLength(Tail, GptTailSectors * GptSectorSize);
    F.ReadBuffer(Head[0], Length(Head));
    F.Seek(Size - Length(Tail), soBeginning);
    F.ReadBuffer(Tail[0], Length(Tail));
  finally
    F.Free;
  end;
  Summary.TotalSectors := Total;

  if (Head[510] <> $55) or (Head[511] <> $AA) then
    Exit(Fail(#$DA#$C1#$C8#$C9#$D3#$CE#$C9#$CA' MBR: '#$CE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' 55AA'));
  if (Head[446 + 4] <> $EE) or (GetLE32(Head, 446 + 8) <> 1) then
    Exit(Fail(#$DA#$C1#$C8#$C9#$D3#$CE#$C9#$CA' MBR: '#$D0#$C5#$D2#$DB#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$CE#$C5' '#$D4#$C9#$D0#$D5' EE '#$DA' LBA 1'));
  if Total - 1 > $FFFFFFFF then
    Calc := $FFFFFFFF
  else
    Calc := LongWord(Total - 1);
  if GetLE32(Head, 446 + 12) <> Calc then
    Exit(Fail(#$DA#$C1#$C8#$C9#$D3#$CE#$C9#$CA' MBR: '#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$D0#$CF#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$C9#$D3#$CB''));
  for I := 446 + 16 to 509 do
    if Head[I] <> 0 then
      Exit(Fail(#$DA#$C1#$C8#$C9#$D3#$CE#$C9#$CA' MBR: '#$DA#$C1#$CA#$D7#$A6' '#$D2#$CF#$DA#$C4#$A6#$CC#$C9''));
  for I := 0 to 445 do
    if Head[I] <> 0 then
      Exit(Fail(#$DA#$C1#$C8#$C9#$D3#$CE#$C9#$CA' MBR: '#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$D7#$C1#$CC#$D8#$CE#$C9#$CA' '#$CB#$CF#$C4''));

  if not CheckHeader(Head, GptSectorSize, 1, Total - 1, 2, #$CF#$D3#$CE#$CF#$D7#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'') then
    Exit;
  if not CheckHeader(Tail, GptTableSectors * GptSectorSize, Total - 1, 1,
    Total - GptTailSectors, #$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'') then
    Exit;

  SetLength(Table, GptTableSectors * GptSectorSize);
  SetLength(BTable, GptTableSectors * GptSectorSize);
  for I := 0 to Length(Table) - 1 do
  begin
    Table[I] := Head[2 * GptSectorSize + I];
    BTable[I] := Tail[I];
  end;
  if GptCrc32(Table, 0, Length(Table)) <> GetLE32(Head, GptSectorSize + 88) then
    Exit(Fail(#$CF#$D3#$CE#$CF#$D7#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1': CRC '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1''));
  if GptCrc32(BTable, 0, Length(BTable)) <> GetLE32(Tail, GptTableSectors * GptSectorSize + 88) then
    Exit(Fail(#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$D1': CRC '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1''));
  for I := 0 to Length(Table) - 1 do
    if Table[I] <> BTable[I] then
      Exit(Fail(#$CF#$D3#$CE#$CF#$D7#$CE#$C1' '#$CA' '#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6' '#$D2#$A6#$DA#$CE#$A6''));
  SetLength(Hdr, 16);
  SetLength(BHdr, 16);
  for I := 0 to 15 do
  begin
    Hdr[I] := Head[GptSectorSize + 56 + I];
    BHdr[I] := Tail[GptTableSectors * GptSectorSize + 56 + I];
    if Hdr[I] <> BHdr[I] then
      Exit(Fail('GUID '#$C4#$C9#$D3#$CB#$C1' '#$D7' '#$CF#$D3#$CE#$CF#$D7#$CE#$CF#$CD#$D5' '#$CA' '#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$CF#$CD#$D5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C1#$C8' '#$D2#$A6#$DA#$CE#$A6''));
  end;
  Summary.DiskGuid := BytesToGuid(Hdr, 0);
  Summary.FirstUsable := GptHeadSectors;
  Summary.LastUsable := Total - GptTailSectors - 1;
  if IsZeroGuid(Summary.DiskGuid) then
    Exit(Fail('GUID '#$C4#$C9#$D3#$CB#$C1' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA''));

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
          Exit(Fail(Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C9#$D0', '#$C1#$CC#$C5' '#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$C4#$C1#$CE#$A6'', [I + 1])));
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
    Exit(Fail(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D2#$CF#$DA#$C4#$A6#$CC#$A6#$D7''));
  for I := 0 to High(Summary.Entries) do
  begin
    E := Summary.Entries[I];
    if IsZeroGuid(E.UniqueGuid) then
      Exit(Fail(Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$C9#$CA' GUID', [I + 1])));
    if (E.FirstLba < Summary.FirstUsable) or (E.LastLba > Summary.LastUsable) or
       (E.LastLba < E.FirstLba) then
      Exit(Fail(Format(#$DA#$C1#$D0#$C9#$D3' %d: '#$CD#$C5#$D6#$A6' '#$D0#$CF#$DA#$C1' '#$CB#$CF#$D2#$C9#$D3#$CE#$CF#$C0' '#$CF#$C2#$CC#$C1#$D3#$D4#$C0'', [I + 1])));
    for K := 0 to I - 1 do
    begin
      if SameText(E.UniqueGuid, Summary.Entries[K].UniqueGuid) then
        Exit(Fail(Format(#$DA#$C1#$D0#$C9#$D3#$C9' %d '#$A6' %d '#$CD#$C1#$C0#$D4#$D8' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CA' '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$C9#$CA' GUID', [K + 1, I + 1])));
      if (E.FirstLba <= Summary.Entries[K].LastLba) and
         (Summary.Entries[K].FirstLba <= E.LastLba) then
        Exit(Fail(Format(#$DA#$C1#$D0#$C9#$D3#$C9' %d '#$A6' %d '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1'', [K + 1, I + 1])));
    end;
  end;
  Err := '';
  Result := True;
end;

begin
  InitCrc;
end.
