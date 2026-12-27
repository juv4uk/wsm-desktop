{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читач FAT12, FAT16 і FAT32: томи на диску (GPT, MBR або файлова система на весь диск), вміст
  тек і початок файла. Лише читання: запису в модулі нема. Сектори дає виклик TFatRead.

  Дані з диска вважаються чужими: кожне поле перевіряється до використання, ланцюжки кластерів
  мають межу довжини.

  Межі: сектор 512 байтів; розширені розділи MBR не розбираються; у теці не більше
  FatMaxEntries записів; короткі імена з не-ASCII байтами показуються зі знаком питання.
}
unit vy_fat;

{$mode fpc}{$H+}{$CODEPAGE UTF8}{$Q-}{$R-}

interface

const
  FatMaxEntries = 512;

type
  TFatBlock = array[0..511] of Byte;
  { Читає один сектор диска Disk. False, якщо не вдалося. }
  TFatRead = function(Disk: LongInt; Lba: QWord; var Data: TFatBlock): Boolean;

  TFatVolume = record
    Disk: LongInt;
    Partition: LongInt;        { 0: увесь диск; інакше номер розділу від 1 }
    Bits: LongInt;             { 12, 16 або 32 }
    Start: QWord;              { перший сектор тому на диску }
    Total: LongWord;           { секторів у томі }
    PerCluster: LongWord;
    FatStart, FatSectors: LongWord;
    RootStart, RootSectors: LongWord;  { FAT12 і FAT16: нерухомий корінь }
    RootCluster: LongWord;     { FAT32 }
    DataStart: LongWord;
    Clusters: LongWord;        { кластери даних мають номери 2 .. Clusters + 1 }
  end;
  TFatVolumes = array of TFatVolume;

  TFatEntry = record
    Name: string;              { UTF-8 }
    IsDir: Boolean;
    Size: LongWord;
    Cluster: LongWord;
  end;
  TFatEntries = array of TFatEntry;

{ Додає в Volumes усі томи FAT диска. }
procedure FatFindVolumes(Read: TFatRead; Disk: LongInt; DiskSectors: QWord;
  var Volumes: TFatVolumes);

{ Вміст теки; Cluster = 0 це корінь. False: сектор не прочитано або структура зіпсована.
  Truncated: записів більше за FatMaxEntries. }
function FatList(Read: TFatRead; const V: TFatVolume; Cluster: LongWord;
  var Entries: TFatEntries; var Truncated: Boolean): Boolean;

{ Перші Max байтів файла. False, якщо їх не вдалося прочитати. }
function FatReadHead(Read: TFatRead; const V: TFatVolume; const E: TFatEntry; Max: LongInt;
  var Data: RawByteString): Boolean;

implementation

const
  SectorBytes = 512;
  { Найбільша тека FAT: 65536 записів. }
  DirSectorLimit = 4096;

type
  TFatCache = record
    Valid: Boolean;
    Lba: QWord;
    Data: TFatBlock;
  end;

function W16(const B: TFatBlock; At: LongInt): LongWord;
begin
  W16 := B[At] or (LongWord(B[At + 1]) shl 8);
end;

function D32(const B: TFatBlock; At: LongInt): LongWord;
begin
  D32 := W16(B, At) or (W16(B, At + 2) shl 16);
end;

function Q64(const B: TFatBlock; At: LongInt): QWord;
begin
  Q64 := D32(B, At) or (QWord(D32(B, At + 4)) shl 32);
end;

function Signed55AA(const B: TFatBlock): Boolean;
begin
  Signed55AA := (B[510] = $55) and (B[511] = $AA);
end;

{ Розбирає завантажувальний сектор тому. Limit: скільки секторів від Start є на диску. }
function FatOpen(Read: TFatRead; Disk: LongInt; Start, Limit: QWord;
  var V: TFatVolume): Boolean;
var
  B: TFatBlock;
  PerCluster, Reserved, Fats, RootEntries, Fat16, Total: LongWord;
  FatSectors, RootSectors, DataStart, Need: QWord;
begin
  FatOpen := False;
  FillChar(V, SizeOf(V), 0);
  if (Limit = 0) or (not Read(Disk, Start, B)) then
    Exit;
  if (not Signed55AA(B)) or ((B[0] <> $EB) and (B[0] <> $E9)) then
    Exit;
  PerCluster := B[13];
  Reserved := W16(B, 14);
  Fats := B[16];
  RootEntries := W16(B, 17);
  Total := W16(B, 19);
  if Total = 0 then
    Total := D32(B, 32);
  Fat16 := W16(B, 22);
  FatSectors := Fat16;
  if FatSectors = 0 then
    FatSectors := D32(B, 36);
  if (W16(B, 11) <> SectorBytes) or (PerCluster = 0) or
     ((PerCluster and (PerCluster - 1)) <> 0) or (Reserved = 0) or (Fats = 0) or (Fats > 4) or
     (FatSectors = 0) or (Total = 0) or (Total > Limit) then
    Exit;
  RootSectors := (QWord(RootEntries) * 32 + SectorBytes - 1) div SectorBytes;
  DataStart := Reserved + QWord(Fats) * FatSectors + RootSectors;
  if DataStart >= Total then
    Exit;

  V.Disk := Disk;
  V.Start := Start;
  V.Total := Total;
  V.PerCluster := PerCluster;
  V.FatStart := Reserved;
  V.FatSectors := LongWord(FatSectors);
  V.RootStart := LongWord(Reserved + QWord(Fats) * FatSectors);
  V.RootSectors := LongWord(RootSectors);
  V.DataStart := LongWord(DataStart);
  V.Clusters := LongWord((Total - DataStart) div PerCluster);
  if (V.Clusters = 0) or (V.Clusters >= $0FFFFFF0) then
    Exit;
  if V.Clusters < 4085 then
    V.Bits := 12
  else if V.Clusters < 65525 then
    V.Bits := 16
  else
    V.Bits := 32;
  if V.Bits = 32 then
  begin
    V.RootCluster := D32(B, 44);
    if (RootEntries <> 0) or (Fat16 <> 0) or (V.RootCluster < 2) or
       (V.RootCluster >= V.Clusters + 2) then
      Exit;
  end
  else if (RootEntries = 0) or (Fat16 = 0) then
    Exit;
  { Таблиця мусить мати запис для кожного кластера. }
  Need := (QWord(V.Clusters) + 2) * LongWord(V.Bits);
  if FatSectors * SectorBytes * 8 < Need then
    Exit;
  FatOpen := True;
end;

procedure Add(var Volumes: TFatVolumes; const V: TFatVolume; Partition: LongInt);
var
  N: LongInt;
begin
  N := Length(Volumes);
  SetLength(Volumes, N + 1);
  Volumes[N] := V;
  Volumes[N].Partition := Partition;
end;

procedure FindGpt(Read: TFatRead; Disk: LongInt; DiskSectors: QWord; var Volumes: TFatVolumes);
var
  H, E: TFatBlock;
  Table, First, Last: QWord;
  Count, Size, I, At: LongWord;
  J: LongInt;
  Used: Boolean;
  V: TFatVolume;
begin
  if (not Read(Disk, 1, H)) or (Q64(H, 0) <> QWord($5452415020494645)) then   { "EFI PART" }
    Exit;
  Table := Q64(H, 72);
  Count := D32(H, 80);
  Size := D32(H, 84);
  if ((Size <> 128) and (Size <> 256) and (Size <> 512)) or (Table >= DiskSectors) then
    Exit;
  if Count > 128 then
    Count := 128;
  I := 0;
  while I < Count do
  begin
    At := I * Size;
    if (Table + At div SectorBytes >= DiskSectors) or
       (not Read(Disk, Table + At div SectorBytes, E)) then
      Exit;
    At := At mod SectorBytes;
    Used := False;
    for J := 0 to 15 do
      if E[At + LongWord(J)] <> 0 then
        Used := True;
    if Used then
    begin
      First := Q64(E, At + 32);
      Last := Q64(E, At + 40);
      if (First > 0) and (First < DiskSectors) and (Last >= First) and (Last < DiskSectors) and
         FatOpen(Read, Disk, First, Last - First + 1, V) then
        Add(Volumes, V, LongInt(I) + 1);
    end;
    Inc(I);
  end;
end;

procedure FatFindVolumes(Read: TFatRead; Disk: LongInt; DiskSectors: QWord;
  var Volumes: TFatVolumes);
var
  B: TFatBlock;
  V: TFatVolume;
  I, At: LongInt;
  Start, Count: QWord;
begin
  if (not Assigned(Read)) or (DiskSectors = 0) then
    Exit;
  if FatOpen(Read, Disk, 0, DiskSectors, V) then
  begin
    Add(Volumes, V, 0);
    Exit;
  end;
  if (not Read(Disk, 0, B)) or (not Signed55AA(B)) then
    Exit;
  for I := 0 to 3 do
    if B[446 + I * 16 + 4] = $EE then          { захисний MBR: справжня таблиця GPT }
    begin
      FindGpt(Read, Disk, DiskSectors, Volumes);
      Exit;
    end;
  for I := 0 to 3 do
  begin
    At := 446 + I * 16;
    Start := D32(B, At + 8);
    Count := D32(B, At + 12);
    if (B[At + 4] = 0) or (Start = 0) or (Count = 0) or (Start >= DiskSectors) then
      Continue;
    if Count > DiskSectors - Start then
      Count := DiskSectors - Start;
    if FatOpen(Read, Disk, Start, Count, V) then
      Add(Volumes, V, I + 1);
  end;
end;

function ValidCluster(const V: TFatVolume; C: LongWord): Boolean;
begin
  ValidCluster := (C >= 2) and (C < V.Clusters + 2);
end;

function ClusterLba(const V: TFatVolume; C: LongWord): QWord;
begin
  ClusterLba := V.Start + V.DataStart + QWord(C - 2) * V.PerCluster;
end;

function FatByte(Read: TFatRead; const V: TFatVolume; var Cache: TFatCache; Offset: QWord;
  var Value: Byte): Boolean;
var
  Lba: QWord;
begin
  FatByte := False;
  Value := 0;
  if Offset div SectorBytes >= V.FatSectors then
    Exit;
  Lba := V.Start + V.FatStart + Offset div SectorBytes;
  if (not Cache.Valid) or (Cache.Lba <> Lba) then
  begin
    Cache.Valid := Read(V.Disk, Lba, Cache.Data);
    Cache.Lba := Lba;
    if not Cache.Valid then
      Exit;
  end;
  Value := Cache.Data[Offset mod SectorBytes];
  FatByte := True;
end;

{ Наступний кластер ланцюжка; Next = 0 це кінець. False: не прочитано або запис негодящий. }
function NextCluster(Read: TFatRead; const V: TFatVolume; var Cache: TFatCache; C: LongWord;
  var Next: LongWord): Boolean;
var
  Offset: QWord;
  Raw, Last: LongWord;
  I, Width: LongInt;
  B: Byte;
begin
  NextCluster := False;
  Next := 0;
  case V.Bits of
    12: begin Offset := QWord(C) + C div 2; Width := 2; Last := $FF8; end;
    16: begin Offset := QWord(C) * 2; Width := 2; Last := $FFF8; end;
  else
    begin Offset := QWord(C) * 4; Width := 4; Last := $0FFFFFF8; end;
  end;
  Raw := 0;
  for I := 0 to Width - 1 do
  begin
    if not FatByte(Read, V, Cache, Offset + LongWord(I), B) then
      Exit;
    Raw := Raw or (LongWord(B) shl (8 * I));
  end;
  if V.Bits = 12 then
  begin
    if Odd(C) then
      Raw := Raw shr 4
    else
      Raw := Raw and $FFF;
  end
  else if V.Bits = 32 then
    Raw := Raw and $0FFFFFFF;
  if Raw >= Last then
    Exit(True);
  { Кластер, що посилається сам на себе, це зіпсована таблиця. Довші кільця спиняють межі
    довжини теки й файла. }
  if (not ValidCluster(V, Raw)) or (Raw = C) then
    Exit;
  Next := Raw;
  NextCluster := True;
end;

procedure AppendUtf8(var S: RawByteString; Code: LongWord);
begin
  if Code < $80 then
  begin
    if (Code < 32) or (Code = Ord('/')) then
      Code := Ord('?');
    S := S + AnsiChar(Code);
  end
  else if Code < $800 then
    S := S + AnsiChar($C0 or (Code shr 6)) + AnsiChar($80 or (Code and $3F))
  else if Code < $10000 then
    S := S + AnsiChar($E0 or (Code shr 12)) + AnsiChar($80 or ((Code shr 6) and $3F)) +
      AnsiChar($80 or (Code and $3F))
  else
    S := S + AnsiChar($F0 or (Code shr 18)) + AnsiChar($80 or ((Code shr 12) and $3F)) +
      AnsiChar($80 or ((Code shr 6) and $3F)) + AnsiChar($80 or (Code and $3F));
end;

function AsText(const S: RawByteString): string;
var
  R: RawByteString;
begin
  R := S;
  SetCodePage(R, CP_UTF8, False);
  AsText := R;
end;

type
  TLfn = record
    Next: LongInt;             { який номер запису чекаємо; 0: ім'я зібране; -1: нема }
    Sum: Byte;
    Count: LongInt;            { скільки записів }
    Units: array[0..259] of Word;
  end;

procedure LfnTake(var L: TLfn; const B: TFatBlock; At: LongInt);
const
  Places: array[0..12] of Byte = (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);
var
  Number, I: LongInt;
begin
  Number := B[At] and $1F;
  if (B[At] and $40) <> 0 then
  begin
    if (Number < 1) or (Number > 20) then
    begin
      L.Next := -1;
      Exit;
    end;
    L.Count := Number;
    L.Sum := B[At + 13];
  end
  else if (L.Next < 1) or (Number <> L.Next) or (B[At + 13] <> L.Sum) then
  begin
    L.Next := -1;
    Exit;
  end;
  for I := 0 to 12 do
    L.Units[(Number - 1) * 13 + I] := Word(W16(B, At + Places[I]));
  L.Next := Number - 1;
end;

function LfnName(const L: TLfn): string;
var
  S: RawByteString;
  I, N: LongInt;
  C, D: LongWord;
begin
  S := '';
  I := 0;
  N := L.Count * 13;
  while I < N do
  begin
    C := L.Units[I];
    if (C = 0) or (C = $FFFF) then
      Break;
    if (C >= $D800) and (C <= $DBFF) and (I + 1 < N) then
    begin
      D := L.Units[I + 1];
      if (D >= $DC00) and (D <= $DFFF) then
      begin
        C := $10000 + ((C - $D800) shl 10) + (D - $DC00);
        Inc(I);
      end;
    end;
    AppendUtf8(S, C);
    Inc(I);
  end;
  LfnName := AsText(S);
end;

function ShortSum(const B: TFatBlock; At: LongInt): Byte;
var
  I: LongInt;
begin
  ShortSum := 0;
  for I := 0 to 10 do
    ShortSum := Byte(((ShortSum and 1) shl 7) + (ShortSum shr 1) + B[At + I]);
end;

function ShortName(const B: TFatBlock; At: LongInt): string;
var
  S, Ext: RawByteString;

  function Part(From, Len: LongInt; Lower: Boolean): RawByteString;
  var
    I, Last: LongInt;
    C: Byte;
  begin
    Part := '';
    Last := From + Len - 1;
    while (Last >= From) and (B[At + Last] = $20) do
      Dec(Last);
    for I := From to Last do
    begin
      C := B[At + I];
      if (C < 32) or (C >= 127) or (C = Ord('/')) then
        C := Ord('?')
      else if Lower and (C >= Ord('A')) and (C <= Ord('Z')) then
        C := C + 32;
      Part := Part + AnsiChar(C);
    end;
  end;

begin
  S := Part(0, 8, (B[At + 12] and $08) <> 0);
  Ext := Part(8, 3, (B[At + 12] and $10) <> 0);
  if Ext <> '' then
    S := S + '.' + Ext;
  ShortName := AsText(S);
end;

function FatList(Read: TFatRead; const V: TFatVolume; Cluster: LongWord;
  var Entries: TFatEntries; var Truncated: Boolean): Boolean;
var
  L: TLfn;
  Count: LongInt;
  Done: Boolean;

  procedure Sector(const B: TFatBlock);
  var
    I, At: LongInt;
    Attr: Byte;
    E: TFatEntry;
  begin
    for I := 0 to SectorBytes div 32 - 1 do
    begin
      At := I * 32;
      if B[At] = 0 then
      begin
        Done := True;
        Exit;
      end;
      Attr := B[At + 11];
      if B[At] = $E5 then
        L.Next := -1
      else if (Attr and $3F) = $0F then
        LfnTake(L, B, At)
      else if (Attr and $08) <> 0 then      { мітка тому }
        L.Next := -1
      else
      begin
        if (L.Next = 0) and (L.Sum = ShortSum(B, At)) then
          E.Name := LfnName(L)
        else
          E.Name := ShortName(B, At);
        L.Next := -1;
        E.IsDir := (Attr and $10) <> 0;
        E.Cluster := W16(B, At + 26);
        if V.Bits = 32 then
          E.Cluster := E.Cluster or (W16(B, At + 20) shl 16);
        E.Size := D32(B, At + 28);
        if (E.Name <> '') and (E.Name <> '.') and (E.Name <> '..') then
        begin
          if Count >= FatMaxEntries then
          begin
            Truncated := True;
            Done := True;
            Exit;
          end;
          Entries[Count] := E;
          Inc(Count);
        end;
      end;
    end;
  end;

  { Тіло FatList винесено в Scan: доти воно було в блоці винятків із finally,
    який виконував SetLength(Entries, Count) на кожному виході. У FPC mode
    винятків немає (#3413), тож те саме робить виклик після Scan. }
  function Scan: Boolean;
  var
    B: TFatBlock;
    Cache: TFatCache;
    C, Next, S, Sectors: LongWord;
  begin
    Scan := False;
    Cache.Valid := False;
    if (Cluster = 0) and (V.Bits <> 32) then
    begin
      S := 0;
      while (S < V.RootSectors) and not Done do
      begin
        if not Read(V.Disk, V.Start + V.RootStart + S, B) then
          Exit;
        Sector(B);
        Inc(S);
      end;
      Exit(True);
    end;
    C := Cluster;
    if C = 0 then
      C := V.RootCluster;
    Sectors := 0;
    while not Done do
    begin
      if not ValidCluster(V, C) then
        Exit;
      S := 0;
      while (S < V.PerCluster) and not Done do
      begin
        { Межа теки водночас спиняє зациклений ланцюжок. }
        if Sectors >= DirSectorLimit then
          Exit;
        if not Read(V.Disk, ClusterLba(V, C) + S, B) then
          Exit;
        Sector(B);
        Inc(S);
        Inc(Sectors);
      end;
      if Done then
        Break;
      if not NextCluster(Read, V, Cache, C, Next) then
        Exit;
      if Next = 0 then
        Break;
      C := Next;
    end;
    Scan := True;
  end;

begin
  FatList := False;
  Truncated := False;
  SetLength(Entries, FatMaxEntries);
  Count := 0;
  Done := False;
  L.Next := -1;
  FatList := Scan;
  SetLength(Entries, Count);
end;

function FatReadHead(Read: TFatRead; const V: TFatVolume; const E: TFatEntry; Max: LongInt;
  var Data: RawByteString): Boolean;
var
  B: TFatBlock;
  Cache: TFatCache;
  Want, Got, Part, C, Next, S, Steps: LongWord;
begin
  FatReadHead := False;
  Data := '';
  if E.IsDir or (Max < 0) then
    Exit;
  Want := E.Size;
  if Want > LongWord(Max) then
    Want := LongWord(Max);
  SetLength(Data, Want);
  Got := 0;
  C := E.Cluster;
  Steps := 0;
  Cache.Valid := False;
  while Got < Want do
  begin
    { Ланцюжок коротший за розмір, зациклений чи негодящий: не вигадувати вміст. }
    if (not ValidCluster(V, C)) or (Steps >= V.Clusters) then
      Break;
    S := 0;
    while (S < V.PerCluster) and (Got < Want) do
    begin
      if not Read(V.Disk, ClusterLba(V, C) + S, B) then
      begin
        Data := '';
        Exit;
      end;
      Part := Want - Got;
      if Part > SectorBytes then
        Part := SectorBytes;
      Move(B[0], Data[Got + 1], Part);
      Inc(Got, Part);
      Inc(S);
    end;
    if Got >= Want then
      Break;
    if not NextCluster(Read, V, Cache, C, Next) then
      Break;
    C := Next;
    Inc(Steps);
  end;
  FatReadHead := Got = Want;
  if not FatReadHead then
    Data := '';
end;

end.
