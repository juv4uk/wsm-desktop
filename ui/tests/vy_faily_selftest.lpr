{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Файли у вікні «Диски»: читач FAT (vy_fat), стан і рядки (vy_faily_view) та вікно (vy_diski)
  на підставних дисках у пам'яті. Справжніх дисків не чіпає.

  Диск 0: GPT з розділом FAT32, зробленим нашим записувачем wsm_fat32.
  Диск 1: FAT12 на весь диск, складений тут побайтово (українські імена, видалений запис,
          ланцюжок через межу сектора таблиці, зациклені ланцюжки).
  Диск 2: той самий FAT12 розділом MBR.
  Диск 3: без файлової системи.
}
program vy_faily_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  cwstring, SysUtils, Classes, vy_region, vy_frame, vy_events, vy_cmd, vy_core,
  vy_scene, vy_app, vy_os, vy_os_types, vy_fat, vy_faily_view, vy_diski, vy_out,
  wsm_fat32, wsm_gpt_image, vy_wm_menu, vy_wm_paint;

const
  EspStart = 2048;
  EspSectors = 80000;
  GptSectors = EspStart + EspSectors + 34;
  { FAT12: 1 завантажувальний, дві таблиці по 2 сектори, корінь 2 сектори, далі дані. }
  SmallSectors = 600;
  SmallData = 7;                    { перший сектор даних: кластер 2 }
  MbrStart = 8;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;
  Big: TMemoryStream;
  Small: array[0..SmallSectors * 512 - 1] of Byte;
  Mbr: array[0..511] of Byte;
  FailLba: QWord = QWord(-1);       { сектор диска 1, на якому «збій» }
  Disks: LongInt = 4;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Dump;
var
  R: LongInt;
begin
  for R := 0 to FailyRows - 1 do
    WriteLn('  ', R:2, ' ', FailyLine(R));
end;

{ --- диски ----------------------------------------------------------- }

function Info(Index: LongInt; var Name: string; var Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Info := (Index >= 0) and (Index < Disks);
  if not Info then
    Exit;
  case Index of
    0: begin Name := 'SATA 00:1f.2 порт 0'; Sectors := GptSectors; end;
    1: begin Name := 'USB порт 2'; Sectors := SmallSectors; end;
    2: begin Name := 'NVMe 00:04.0'; Sectors := MbrStart + SmallSectors; end;
  else
    begin Name := 'VirtIO 00:03.0'; Sectors := 64; end;
  end;
end;

function ReadHook(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
begin
  FillChar(Data, SizeOf(Data), 0);
  ReadHook := OsDiskOk;
  case Index of
    0:
      begin
        Big.Position := Int64(Lba) * 512;
        Big.Read(Data, 512);
      end;
    1:
      begin
        if Lba = FailLba then
          begin
            ReadHook := OsDiskFail;
            Exit;
          end;
        Move(Small[Lba * 512], Data, 512);
      end;
    2:
      if Lba = 0 then
        Move(Mbr, Data, 512)
      else if Lba >= MbrStart then
        Move(Small[(Lba - MbrStart) * 512], Data, 512);
  end;
end;

{ --- складання FAT12 -------------------------------------------------- }

procedure Put16(At: LongInt; V: Word);
begin
  Small[At] := V and $FF;
  Small[At + 1] := V shr 8;
end;

procedure Put32(At: LongInt; V: LongWord);
begin
  Put16(At, V and $FFFF);
  Put16(At + 2, V shr 16);
end;

procedure PutStr(At: LongInt; const S: AnsiString);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    Small[At + I - 1] := Ord(S[I]);
end;

procedure FatSet(Cluster, Value: LongInt);
var
  Copy_, At: LongInt;
begin
  for Copy_ := 0 to 1 do
  begin
    At := (1 + Copy_ * 2) * 512 + Cluster + Cluster div 2;
    if Odd(Cluster) then
    begin
      Small[At] := (Small[At] and $0F) or ((Value and $0F) shl 4);
      Small[At + 1] := Value shr 4;
    end
    else
    begin
      Small[At] := Value and $FF;
      Small[At + 1] := (Small[At + 1] and $F0) or ((Value shr 8) and $0F);
    end;
  end;
end;

function ClusterAt(Cluster: LongInt): LongInt;
begin
  ClusterAt := (SmallData + Cluster - 2) * 512;
end;

{ Короткий запис теки (11 байтів імені). }
procedure ShortEntry(At: LongInt; const Name: AnsiString; Attr: Byte; Cluster: Word;
  Size: LongWord);
begin
  PutStr(At, Name);
  Small[At + 11] := Attr;
  Put16(At + 26, Cluster);
  Put32(At + 28, Size);
end;

{ Довге ім'я перед коротким записом; повертає зсув короткого. }
function LongEntry(At: LongInt; const Name: UnicodeString; const Short: AnsiString): LongInt;
const
  Places: array[0..12] of Byte = (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);
var
  Parts, Part, I, K: LongInt;
  Sum: Byte;
  C: Word;
begin
  Sum := 0;
  for I := 1 to 11 do
    Sum := Byte(((Sum and 1) shl 7) + (Sum shr 1) + Ord(Short[I]));
  Parts := (Length(Name) + 12) div 13;
  for Part := Parts downto 1 do
  begin
    Small[At] := Part;
    if Part = Parts then
      Small[At] := Part or $40;
    Small[At + 11] := $0F;
    Small[At + 13] := Sum;
    for I := 0 to 12 do
    begin
      K := (Part - 1) * 13 + I + 1;
      if K <= Length(Name) then
        C := Ord(Name[K])
      else if K = Length(Name) + 1 then
        C := 0
      else
        C := $FFFF;
      Put16(At + Places[I], C);
    end;
    Inc(At, 32);
  end;
  LongEntry := At;
end;

function LongText(I: LongInt): AnsiString;
begin
  LongText := 'рядок ' + IntToStr(I) + ' довгого файла на флешці';
end;

procedure BuildSmall;
var
  At, I, C: LongInt;
  Content: AnsiString;
  Root: LongInt;
begin
  FillChar(Small, SizeOf(Small), 0);
  Small[0] := $EB; Small[1] := $3C; Small[2] := $90;
  PutStr(3, 'WSMTEST ');
  Put16(11, 512);
  Small[13] := 1;               { секторів на кластер }
  Put16(14, 1);                 { зарезервовано }
  Small[16] := 2;               { таблиць }
  Put16(17, 32);                { записів кореня }
  Put16(19, SmallSectors);
  Small[21] := $F8;
  Put16(22, 2);                 { секторів на таблицю }
  Small[510] := $55; Small[511] := $AA;
  FatSet(0, $FF8);
  FatSet(1, $FFF);

  Root := 5 * 512;
  At := Root;
  ShortEntry(At, 'WSM FLASH  ', $08, 0, 0);                 { мітка тому }
  Inc(At, 32);
  ShortEntry(At, 'GONE    TXT', $20, 2, 5);                 { видалений }
  Small[At] := $E5;
  Inc(At, 32);
  { Файл на три кластери 341..343: запис кластера 341 лежить на межі секторів таблиці. }
  Content := '';
  for I := 1 to 25 do
    Content := Content + LongText(I) + #13#10;
  At := LongEntry(At, UTF8Decode('довгий лист про вишню.txt'), 'DOVGYJ~1TXT');
  ShortEntry(At, 'DOVGYJ~1TXT', $20, 341, Length(Content));
  Inc(At, 32);
  for I := 0 to (Length(Content) - 1) div 512 do
  begin
    C := 341 + I;
    Move(Content[I * 512 + 1], Small[ClusterAt(C)],
      512 * Ord(Length(Content) - I * 512 >= 512) +
      (Length(Content) - I * 512) * Ord(Length(Content) - I * 512 < 512));
    if (I + 1) * 512 < Length(Content) then
      FatSet(C, C + 1)
    else
      FatSet(C, $FFF);
  end;
  { Тека з українським ім'ям і файлом усередині. }
  At := LongEntry(At, UTF8Decode('Нотатки'), 'NOTATKY    ');
  ShortEntry(At, 'NOTATKY    ', $10, 10, 0);
  Inc(At, 32);
  FatSet(10, $FFF);
  ShortEntry(ClusterAt(10), '.          ', $10, 10, 0);
  ShortEntry(ClusterAt(10) + 32, '..         ', $10, 0, 0);
  ShortEntry(ClusterAt(10) + 64, 'READ    ME ', $20, 11, 12);   { 6 літер, 12 байтів UTF-8 }
  Small[ClusterAt(10) + 64 + 12] := $18;                    { малими: read.me }
  FatSet(11, $FFF);
  PutStr(ClusterAt(11), 'привіт');
  { Двійковий файл. }
  ShortEntry(At, 'KERNEL  BIN', $20, 12, 4);
  Inc(At, 32);
  FatSet(12, $FFF);
  Small[ClusterAt(12)] := 1;
  { Зіпсоване: розмір більший за ланцюжок, що замкнений сам на себе. }
  ShortEntry(At, 'LOOP    TXT', $20, 20, 1000000);
  Inc(At, 32);
  FatSet(20, 20);
  { Тека, чий ланцюжок замкнений і без кінця записів. }
  ShortEntry(At, 'ENDLESS    ', $10, 30, 0);
  FatSet(30, 30);
  for I := 0 to 15 do
    ShortEntry(ClusterAt(30) + I * 32, 'X       TXT', $20, 0, 0);

  FillChar(Mbr, SizeOf(Mbr), 0);
  Mbr[446 + 4] := $01;
  Mbr[446 + 8] := MbrStart;
  Mbr[446 + 12] := SmallSectors and $FF;
  Mbr[446 + 13] := SmallSectors shr 8;
  Mbr[510] := $55; Mbr[511] := $AA;
end;

{ --- складання FAT32 у GPT -------------------------------------------- }

procedure BuildBig;
var
  Sources: TFatSources;
  Temp, Err: string;
  Entries: TGptEntries;
  Head, Tail: TBytes;
  I, N: LongInt;

  procedure Source(const Path: string);
  begin
    SetLength(Sources, N + 1);
    Sources[N].Path := Path;
    Sources[N].SourceFile := Temp;
    Inc(N);
  end;

var
  Text: TStringList;
begin
  Temp := GetTempFileName;
  Text := TStringList.Create;
  Text.LineBreak := #10;
  Text.Add('Вишня читає свій диск.');
  Text.Add('Другий рядок.');
  Text.SaveToFile(Temp);
  Text.Free;
  Sources := nil;
  N := 0;
  Source('EFI/BOOT/BOOTX64.EFI');
  Source('readme of the system.txt');
  for I := 1 to FatMaxEntries + 8 do
    Source('many/f' + IntToStr(I) + '.txt');
  Big := TMemoryStream.Create;
  Big.Size := Int64(GptSectors) * 512;
  FillChar(Big.Memory^, Big.Size, 0);
  Check('FAT32 складено: ' + Err,
    FatFormat(Big, Int64(EspStart) * 512, EspSectors, 'WSM', $1234ABCD, Sources, Err));
  DeleteFile(Temp);
  SetLength(Entries, 1);
  Entries[0].TypeGuid := GuidEsp;
  Entries[0].UniqueGuid := GptDerivedGuid('faily', 'esp');
  Entries[0].FirstLba := EspStart;
  Entries[0].LastLba := EspStart + EspSectors - 1;
  Entries[0].Name := 'ESP';
  GptBuildTables(GptSectors, GptDerivedGuid('faily', 'disk'), Entries, Head, Tail);
  Big.Position := 0;
  Big.Write(Head[0], Length(Head));
  Big.Position := Int64(GptSectors) * 512 - Length(Tail);
  Big.Write(Tail[0], Length(Tail));
end;

{ --- вікно ------------------------------------------------------------ }

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  MenuCmd := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        begin
          MenuCmd := Wm.Apps[A].MenuItems[M, I].Cmd;
          Exit;
        end;
end;

function SameFile(const A, B: string): Boolean;
var
  SA, SB: TMemoryStream;
begin
  SameFile := False;
  if (not FileExists(A)) or (not FileExists(B)) then
    Exit;
  SA := TMemoryStream.Create;
  SB := TMemoryStream.Create;
  SA.LoadFromFile(A);
  SB.LoadFromFile(B);
  SameFile := (SA.Size = SB.Size) and CompareMem(SA.Memory, SB.Memory, SA.Size);
  SA.Free;
  SB.Free;
end;

{ Чи є на екрані рядок, що починається з Prefix; якщо є, вибрати його. }
function Select(const Prefix: string): Boolean;
var
  I, R: LongInt;
begin
  FailyFirst;
  for I := 0 to 1000 do
  begin
    R := FailySelectedRow;
    if (R >= 0) and (Copy(FailyLine(R), 1, Length(Prefix)) = Prefix) then
      begin
        Select := True;
        Exit;
      end;
    FailyMove(1);
  end;
  Select := False;
end;

function Shown(const Part: string): Boolean;
var
  R: LongInt;
begin
  Shown := False;
  for R := 0 to FailyRows - 1 do
    if Pos(Part, FailyLine(R)) > 0 then
      begin
        Shown := True;
        Exit;
      end;
end;

var
  P, I: LongInt;
  Wide: Boolean;

begin
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  RgnClear(Dmg);
  BuildSmall;
  BuildBig;

  { --- без дисків --- }
  FailyReset;
  Check('без дисків вікно пояснює причину', (FailyLine(1) = 'Дисків для читання нема') and
    (not FailyCanOpen) and (not FailyCanBack));
  FailyOpen;
  FailyBack;
  FailyMove(3);
  Check('без дисків дії нічого не ламають', FailySelectedRow = -1);

  OsSetDiskHooks(@Info, @ReadHook);
  FailyRefresh;

  { --- томи --- }
  Check('GPT: розділ FAT32',
    FailyLine(3) = 'SATA 00:1f.2 порт 0, розділ 1, FAT32, 39 МіБ');
  Check('увесь диск: FAT12', FailyLine(4) = 'USB порт 2, FAT12, 300 КіБ');
  Check('MBR: розділ FAT12', FailyLine(5) = 'NVMe 00:04.0, розділ 1, FAT12, 300 КіБ');
  Check('диск без файлової системи не том', FailyLine(6) = '');

  { --- FAT32 --- }
  Check('відкрити том', Select('SATA'));
  FailyOpen;
  Check('корінь FAT32', (FailyLine(1) = '/') and Shown('EFI/') and Shown('many/') and
    Shown('readme of the system.txt'));
  Check('тека', Select('EFI/'));
  FailyOpen;
  Check('вкладена тека', Select('BOOT/'));
  FailyOpen;
  Check('шлях', (FailyLine(1) = '/EFI/BOOT') and Select('BOOTX64.EFI'));
  FailyOpen;
  Check('вміст файла', (FailyLine(0) = 'BOOTX64.EFI') and
    (FailyLine(3) = 'Вишня читає свій диск.') and (FailyLine(4) = 'Другий рядок.') and
    (FailyLine(5) = '') and (FailySelectedRow = -1));
  FailyBack;
  Check('назад до теки з тим самим вибором', (FailyLine(1) = '/EFI/BOOT') and
    (Copy(FailyLine(FailySelectedRow), 1, 11) = 'BOOTX64.EFI'));
  FailyBack;
  FailyBack;
  FailyBack;
  Check('назад до списку томів', (not FailyCanBack) and
    (Copy(FailyLine(FailySelectedRow), 1, 4) = 'SATA'));
  FailyOpen;
  Check('велика тека', Select('many/'));
  FailyOpen;
  Check('обрізану теку названо', Pos('показано перші 512', FailyLine(1)) > 0);
  FailyLast;
  Check('прокручування до кінця', FailySelectedRow = FailyFirstRow + FailyListRows - 1);
  FailyReset;

  { --- FAT12 --- }
  Check('том FAT12', Select('USB'));
  FailyOpen;
  Check('українські довгі імена', Shown('довгий лист про вишню.txt') and Shown('Нотатки/'));
  Check('видалений запис і мітку тому не показано', (not Shown('gone')) and
    (not Shown('GONE')) and (not Shown('WSM FLASH')));
  Check('довгий файл', Select('довгий'));
  FailyOpen;
  Check('перший рядок', FailyLine(3) = LongText(1));
  FailyLast;
  Check('ланцюжок через межу сектора таблиці дочитано',
    FailyLine(3 + FailyListRows - 1) = LongText(25));
  FailyBack;
  Check('тека', Select('Нотатки/'));
  FailyOpen;
  Check('коротке ім''я малими', Select('read.me') and (not Shown('..  ')));
  FailyOpen;
  Check('вміст', FailyLine(3) = 'привіт');
  FailyBack;
  FailyBack;
  Check('двійковий файл', Select('KERNEL.BIN'));
  FailyOpen;
  Check('двійкове не друкується', Pos('нульові байти', FailyLine(3)) > 0);
  FailyBack;
  Check('зациклений файл', Select('LOOP.TXT'));
  FailyOpen;
  Check('не читається й не зависає', (FailyLine(2) = 'Файл не прочитано') and
    (FailyLine(1) = '/'));
  Check('зациклена тека', Select('ENDLESS/'));
  FailyOpen;
  Check('не читається, лишаємось на місці', (FailyLine(2) = 'Теку не прочитано') and
    (FailyLine(1) = '/'));
  FailLba := SmallData + 341 - 2;
  Check('збій диска', Select('довгий'));
  FailyOpen;
  Check('збій читання названо', FailyLine(2) = 'Файл не прочитано');
  FailLba := QWord(-1);
  Disks := 1;
  FailyRefresh;
  Check('диск зник: список перечитано', (not FailyCanBack) and (FailyLine(4) = ''));
  Disks := 4;
  FailyRefresh;

  { Жоден рядок не ширший за вікно. }
  Wide := False;
  for I := 0 to FailyRows - 1 do
    if Length(UTF8Decode(FailyLine(I))) > FailyCols then
      Wide := True;
  Check('рядки влазять у вікно', not Wide);

  { --- програма каркаса --- }
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := DiskiRegister;
  AppOpen(Wm, P, Dmg);
  { Меню столу повне: «Док» лишається, бо файли не окрема програма. }
  Check('дії файлів у меню вікна «Диски»', (MenuCmd('Файли на дисках') <> -100) and
    (MenuCmd('Відкрити') = MiDisabled) and (MenuCmd('Назад') = MiDisabled));
  Send(MakeKey(kEnter, 0));
  WmPaintAll(Wm, F);
  Check('Enter без цифр відкриває файли', (not FailyCanBack) and
    (MenuCmd('Файли на дисках') = MiDisabled) and (MenuCmd('Назад') <> MiDisabled) and
    (MenuCmd('Сектор 0') = MiDisabled));
  Send(MakeKey(kDown, 0));
  Send(MakeKey(kEnter, 0));
  Check('клавіші відкривають том', FailyCanBack and (Pos('USB порт 2', FailyLine(0)) = 1));
  Send(MakeKey(kBackspace, 0));
  Check('Backspace вертає до списку томів', not FailyCanBack);
  Send(MakeKey(kBackspace, 0));
  WmPaintAll(Wm, F);
  Check('ще Backspace вертає до секторів', MenuCmd('Файли на дисках') <> MiDisabled);
  Send(MakeKey(kEnter, 0));
  Send(MakeKey(kEnter, 0));

  { --frame ФАЙЛ записує кадр вікна; --check ФАЙЛ звіряє його з еталоном. }
  if (ParamCount >= 2) and (ParamStr(1) = '--frame') then
  begin
    WmPaintAll(Wm, F);
    Check('знімок записано', WritePbm(F, ParamStr(2)) = '');
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '--check') then
  begin
    WmPaintAll(Wm, F);
    Check('кадр записано для звірки', WritePbm(F, ParamStr(2) + '.now') = '');
    Check('кадр збігається з еталоном', SameFile(ParamStr(2), ParamStr(2) + '.now'));
    DeleteFile(ParamStr(2) + '.now');
  end;

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('VY_FAILY_SELFTEST_OK');
  end
  else
  begin
    Dump;
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
