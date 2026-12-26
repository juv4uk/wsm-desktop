{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: перевірка мосту з восьми секторів 512 байтів у блок «Комори» 4096 байтів.
  Тільки пам'ять; жодного пристрою чи запису.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_kernel_komora_selftest;

uses
  SysUtils,
  wsm_block,
  wsm_sha256,
  wsm.kernel_komora,
  wsm_komora_read,
  wsm_komora_build,
  wsm_komora_fixture,
  wsm_komora_types;

type
  TSectors = array[0..15] of TBlockBuffer;
  PSectors = ^TSectors;

var
  { Образ тома для перевірки лічильника запусків: читання й запис ідуть через
    ту саму межу, що в ядрі, але в пам'ять, тож видно і вміст, і сам факт запису. }
  BootsImage: array of Byte;
  BootsWrites: LongInt;
  BootsFlushes: LongInt;
  { Керована відмова: FailAt — номер запису (з нуля), на якому пристрій
    відмовляє один раз і далі працює; Dead — відмовляє назавжди;
    Torn — перед відмовою записує половину блока. }
  BootsFailAt: LongInt = -1;
  BootsFlushFailAt: LongInt = -1;
  BootsDead: Boolean = False;
  BootsTorn: Boolean = False;
  Sectors: TSectors;
  Source: TKomoraSectorSource;
  Block: array[0..4095] of Byte;
  Checks, Failures: LongInt;
  FailLba: LongInt;
  ReadCalls: LongInt;

{ Диск у пам'яті для пошуку розділу: сектор 1 - заголовок GPT, сектор 2 - записи. }
var
  GptDisk: array[0..2] of TBlockBuffer;

function ReadGptSector(Context: Pointer; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  if Lba <= 2 then
    Buffer := GptDisk[Lba];
  ReadGptSector := True;
end;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function FakeReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Inc(ReadCalls);
  FakeReadSector := False;
  if (Context = nil) or (Lba >= 16) then
    Exit;
  if (FailLba >= 0) and (Lba = QWord(FailLba)) then
    Exit;
  Buffer := PSectors(Context)^[Lba];
  FakeReadSector := True;
end;

{ Хостовий секторний адаптер для того самого API, який у ядрі викликає VirtIO. }
function FakeImageReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Builder: TKomoraBuilder;
  Offset: QWord;
begin
  FakeImageReadSector := False;
  if Context = nil then
    Exit;
  Builder := TKomoraBuilder(Context);
  if Lba >= Builder.Total * 8 then
    Exit;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(Builder.Image)) then
    Exit;
  Move(Builder.Image[PtrUInt(Offset)], Buffer[0], SizeOf(Buffer));
  FakeImageReadSector := True;
end;

function BootsReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Offset: QWord;
begin
  BootsReadSector := False;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(BootsImage)) then
    Exit;
  Move(BootsImage[PtrUInt(Offset)], Buffer[0], SizeOf(Buffer));
  BootsReadSector := True;
end;

function BootsWriteSector(Context: Pointer; Lba: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  Offset: QWord;
begin
  Inc(BootsWrites);
  BootsWriteSector := False;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(BootsImage)) then
    Exit;
  if BootsDead then
    Exit;
  if (BootsWrites - 1) = BootsFailAt then
  begin
    if BootsTorn then
      Move(Buffer[0], BootsImage[PtrUInt(Offset)], WSM_BLOCK_SIZE div 2);
    Exit;
  end;
  Move(Buffer[0], BootsImage[PtrUInt(Offset)], SizeOf(Buffer));
  BootsWriteSector := True;
end;

function BootsFlushSectors(Context: Pointer): Boolean;
begin
  Inc(BootsFlushes);
  BootsFlushSectors := (BootsFlushes - 1) <> BootsFlushFailAt;
end;

{ Том із пакетом wsm.state: файл boots заданого вмісту і, якщо Settings
  не порожній, файл settings.conf. }
function BuildStateVolume(const Content, Settings: RawByteString): TKomoraBuilder;
var
  Name: AnsiString;
  Key: TKmHash;
  Root: TKbNode;
begin
  { Лічильник запусків живе в пакеті wsm.state, налаштування — в окремому
    пакеті wsm.settings: це видно з констант модуля, і том мусить мати обидва. }
  Name := 'wsm.state';
  Sha256Buf(@Name[1], Length(Name), Key);
  BuildStateVolume := TKomoraBuilder.Create(256);
  Root := TKbNode.Create(KmKindDir, '');
  Root.AddFile('boots', Content, False);
  BuildStateVolume.AddPackage(Key, Root);
  if Length(Settings) > 0 then
  begin
    Name := 'wsm.settings';
    Sha256Buf(@Name[1], Length(Name), Key);
    Root := TKbNode.Create(KmKindDir, '');
    Root.AddFile('settings.conf', Settings, False);
    BuildStateVolume.AddPackage(Key, Root);
  end;
  BuildStateVolume.Commit('gen1');
end;

function BuildBootsVolume(const Content: RawByteString): TKomoraBuilder;
begin
  BuildBootsVolume := BuildStateVolume(Content, '');
end;

procedure LoadBootsVolume(const Content: RawByteString);
var
  Builder: TKomoraBuilder;
  Generation, Rings: QWord;
begin
  Builder := BuildBootsVolume(Content);
  SetLength(BootsImage, Length(Builder.Image));
  Move(Builder.Image[0], BootsImage[0], Length(Builder.Image));
  BootsWrites := 0;
  BootsFlushes := 0;
  BootsFailAt := -1;
  BootsFlushFailAt := -1;
  BootsDead := False;
  BootsTorn := False;
  Source.ReadSector := @BootsReadSector;
  Source.WriteSector := @BootsWriteSector;
  Source.Flush := @BootsFlushSectors;
  Source.Context := nil;
  Source.SectorCount := Builder.Total * 8;
  Check('boots volume opens through the kernel sector API',
    WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
  Builder.Free;
end;

{ Лічильник запусків: кожен некоректний вміст мусить дати відмову без запису,
  а коректний — рівно одне збільшення, яке переживає повторне читання. }
procedure CheckPartitionLookup;
const
  Head: AnsiString = 'EFI PART';
  LinuxData: array[0..15] of Byte = ($AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4);
var
  Disk: TKomoraSectorSource;
  First, Count: QWord;
  I: LongInt;
begin
  FillChar(GptDisk, SizeOf(GptDisk), 0);
  FillChar(Disk, SizeOf(Disk), 0);
  Disk.ReadSector := @ReadGptSector;
  Disk.SectorCount := 4096;
  Check('disk without GPT is a whole volume',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNoTable);
  for I := 1 to 8 do
    GptDisk[1][I - 1] := Ord(Head[I]);
  GptDisk[1][72] := 2;      { таблиця з сектора 2 }
  GptDisk[1][80] := 4;      { чотири записи }
  GptDisk[1][84] := 128;
  Check('GPT without a data partition is left alone',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNone);
  Move(LinuxData, GptDisk[2][128], 16);
  GptDisk[2][128 + 32] := 100;                { перший сектор }
  GptDisk[2][128 + 40] := 119;                { останній }
  Check('data partition is found and cut to whole blocks',
    (WsmKomoraPartitionFromGpt(Disk, First, Count) = kpFound) and
    (First = 100) and (Count = 16));
  GptDisk[2][128 + 41] := $FF;                { кінець за диском }
  Check('partition past the end of the disk is refused',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNone);
end;

procedure CheckBootsCounter;
var
  Boots: QWord;

  procedure ExpectRefused(const What: string; const Content: RawByteString);
  begin
    LoadBootsVolume(Content);
    Boots := 0;
    Check('boots refuses ' + What + ' as corrupt',
      WsmKernelKomoraCountBoot(Boots) = KmErrCorrupt);
    Check('boots refused ' + What + ' reports no counter', Boots = 0);
    Check('boots refused ' + What + ' writes nothing and flushes nothing',
      (BootsWrites = 0) and (BootsFlushes = 0));
  end;

  procedure ExpectAccepted(const What: string; const Content: RawByteString;
    Expected: QWord);
  begin
    LoadBootsVolume(Content);
    Boots := 0;
    Check('boots accepts ' + What,
      (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = Expected));
    Check('boots accepted ' + What + ' writes a new generation',
      BootsWrites > 0);
  end;

begin
  ExpectRefused('an empty file', '');
  ExpectRefused('a letter', 'garbage');
  ExpectRefused('an inner junk byte', '1x2');
  ExpectRefused('a trailing newline', '5'#10);
  ExpectRefused('a leading zero', '007');
  ExpectRefused('a minus sign', '-1');
  ExpectRefused('a plus sign', '+1');
  ExpectRefused('a trailing space', '1 ');
  ExpectRefused('21 digits', '100000000000000000000');
  ExpectRefused('a value above High(QWord)', '99999999999999999999');
  ExpectRefused('High(QWord) itself', '18446744073709551615');

  ExpectAccepted('zero', '0', 1);
  ExpectAccepted('nine', '9', 10);
  ExpectAccepted('ten', '10', 11);
  ExpectAccepted('ninety-nine', '99', 100);
  ExpectAccepted('a hundred', '100', 101);
  ExpectAccepted('High(QWord) minus one', '18446744073709551614', High(QWord));

  { Том зараз містить High(QWord): інкрементувати нема куди, а мовчазний нуль
    тут був би втратою доказу, що система пам'ятає запуски. }
  Boots := 0;
  Check('boots refuses to increment a stored High(QWord)',
    WsmKernelKomoraCountBoot(Boots) = KmErrCorrupt);
  Check('boots reports no counter after refusing High(QWord)', Boots = 0);

  LoadBootsVolume('41');
  Boots := 0;
  Check('boots increments the stored value',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 42));
  Boots := 0;
  Check('boots reads back what the previous boot wrote',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 43));
end;

function BufferEqualsText(const Data: array of Byte;
  const Expected: RawByteString): Boolean;
var
  I: LongInt;
begin
  BufferEqualsText := Length(Data) >= Length(Expected);
  if not BufferEqualsText then
    Exit;
  for I := 1 to Length(Expected) do
    if Data[I - 1] <> Byte(Expected[I]) then
      Exit(False);
  BufferEqualsText := True;
end;

procedure CheckKomoraFileRead;
var
  Builder: TKomoraBuilder;
  Generation, Rings, Got: QWord;
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  Path, Expected: RawByteString;
  FileData: array[0..8191] of Byte;
  Rc: Integer;
begin
  Builder := TKomoraBuilder.Create(256);
    Builder.IndexFanout := 3;
    Builder.AddPackage(KbKey(1), BuildFirstTree);
    Builder.Commit('first');
    Builder.Commit('second');
    Builder.Commit('third');

    Source.ReadSector := @FakeImageReadSector;
    Source.Context := Builder;
    Source.SectorCount := Builder.Total * 8;

    Rc := WsmKernelKomoraOpenSource(Source, Generation, Rings);
    Check('opens a Komora volume through the kernel sector API', Rc = KmOk);
    if Rc <> KmOk then
    begin
      Builder.Free;
      Exit;
    end;
    Check('selects generation 3 and all three rings',
      (Generation = 3) and (Rings = 3));

    Key := KbKey(1);
    Rc := WsmKernelKomoraPackage(Key, Root);
    Check('looks up package by its content hash', Rc = KmOk);
    if Rc <> KmOk then
    begin
      Builder.Free;
      Exit;
    end;

    Path := 'README';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves an inline file path', Rc = KmOk);
    if Rc <> KmOk then
    begin
      Builder.Free;
      Exit;
    end;
    FillChar(FileData, SizeOf(FileData), $AA);
    Expected := 'readme text';
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads inline file with exact bytes',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));

    Path := 'bin/run';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves a nested file path', Rc = KmOk);
    if Rc <> KmOk then
    begin
      Builder.Free;
      Exit;
    end;
    Expected := Pseudo(1, 5000);
    FillChar(FileData, SizeOf(FileData), $AA);
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads and verifies a two-block Merkle file',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));
  Builder.Free;
end;

function SectorHasByte(const Data: array of Byte; Start, Count: LongInt;
  Value: Byte): Boolean;
var
  I: LongInt;
begin
  SectorHasByte := False;
  for I := Start to Start + Count - 1 do
    if Data[I] <> Value then
      Exit;
  SectorHasByte := True;
end;

{ Том із заданими налаштуваннями (і лічильником запусків) без перевірок. }
procedure LoadStateVolume(const Boots, Settings: RawByteString);
var
  Builder: TKomoraBuilder;
  Generation, Rings: QWord;
begin
  Builder := BuildStateVolume(Boots, Settings);
  SetLength(BootsImage, Length(Builder.Image));
  Move(Builder.Image[0], BootsImage[0], Length(BootsImage));
  BootsWrites := 0;
  BootsFlushes := 0;
  BootsFailAt := -1;
  BootsFlushFailAt := -1;
  BootsDead := False;
  BootsTorn := False;
  Source.ReadSector := @BootsReadSector;
  Source.WriteSector := @BootsWriteSector;
  Source.Flush := @BootsFlushSectors;
  Source.Context := nil;
  Source.SectorCount := Builder.Total * 8;
  Check('state volume opens through the kernel sector API',
    WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
  Builder.Free;
end;

function SettingsText: AnsiString;
var
  Buffer: array[0..8191] of Byte;
  Len: LongWord;
  Rc: Integer;
begin
  SettingsText := '';
  Len := 0;
  Rc := WsmKernelKomoraSettingsRead(@Buffer[0], SizeOf(Buffer), Len);
  if Rc <> KmOk then
    Exit;
  SetLength(SettingsText, Len);
  if Len > 0 then
    Move(Buffer[0], SettingsText[1], Len);
end;

{ Налаштування стола: те, чим #3108 зробив «переживають перезавантаження».
  Досі цей шлях не мав жодної перевірки. }
function CountEntry(Context: Pointer; const E: TKmDirEntry): Boolean;
begin
  Inc(PLongInt(Context)^);
  CountEntry := True;
end;

procedure CheckHome;
var
  Text: AnsiString;
  Count: LongInt;
  Boots: QWord;
begin
  LoadStateVolume('1', 'canvas=960x540');
  Text := 'hello';
  Check('home is absent before the first seed',
    WsmKernelKomoraHomeEach(@CountEntry, @Count) = KmErrNotFound);
  Check('boot count proves the volume', WsmKernelKomoraCountBoot(Boots) = KmOk);
  Check('home seed creates the package',
    WsmKernelKomoraHomeSeed('a.txt', @Text[1], Length(Text)) = KmOk);
  Count := 0;
  Check('home lists the seeded file',
    (WsmKernelKomoraHomeEach(@CountEntry, @Count) = KmOk) and (Count = 1));
  Check('a second seed leaves the package alone',
    WsmKernelKomoraHomeSeed('b.txt', @Text[1], Length(Text)) = KmOk);
  Count := 0;
  Check('home still has one file',
    (WsmKernelKomoraHomeEach(@CountEntry, @Count) = KmOk) and (Count = 1));
end;

procedure CheckSettings;
var
  Buffer: array[0..8191] of Byte;
  Len: LongWord;
  Big, Back: AnsiString;
  NewValue: AnsiString;
  Boots: QWord;
  I: LongInt;
  Rc: Integer;
  Generation, Rings: QWord;
begin
  NewValue := 'canvas=1920x1080';
  LoadStateVolume('1', 'canvas=960x540');
  Check('settings read returns the stored bytes', SettingsText = 'canvas=960x540');

  Check('settings write replaces the file',
    WsmKernelKomoraSettingsWrite(@NewValue[1], Length(NewValue)) = KmOk);
  Check('settings read sees the new value', SettingsText = 'canvas=1920x1080');

  { Перезавантаження: том відкривається знову й бачить записане. }
  Check('volume reopens after a settings write',
    WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
  Check('settings survive reopening the volume', SettingsText = 'canvas=1920x1080');

  { Лічильник запусків живе в тому самому пакеті й не зламався. }
  Boots := 0;
  Check('boots counter still increments next to settings',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 2));
  Check('settings survive a boots write', SettingsText = 'canvas=1920x1080');

  { Файла немає: відмова, а не порожній рядок. }
  LoadStateVolume('1', '');
  Len := 0;
  Rc := WsmKernelKomoraSettingsRead(@Buffer[0], SizeOf(Buffer), Len);
  Check('missing settings file is refused', Rc = KmErrNotFound);
  Check('missing settings reports no length', Len = 0);

  { Порожні налаштування: запис і читання нуля байтів. }
  Check('empty settings are written',
    WsmKernelKomoraSettingsWrite(nil, 0) = KmOk);
  Check('empty settings read back as empty', SettingsText = '');

  { Налаштування, довші за 3840 байтів: новий шлях дерева хешів із #3107. }
  SetLength(Big, 5000);
  for I := 1 to Length(Big) do
    Big[I] := AnsiChar(Ord('a') + (I mod 26));
  Check('large settings are written',
    WsmKernelKomoraSettingsWrite(@Big[1], Length(Big)) = KmOk);
  Back := SettingsText;
  Check('large settings read back exactly', Back = Big);

  { Запис, який не влізає в том: відмова, старі налаштування цілі. }
  Back := SettingsText;
  SetLength(Big, 600 * 4096);
  for I := 1 to Length(Big) do
    Big[I] := AnsiChar(Ord('a') + (I mod 26));
  Check('settings that do not fit are refused',
    WsmKernelKomoraSettingsWrite(@Big[1], Length(Big)) = KmErrLimit);
  Check('refused settings leave the old file intact', SettingsText = Back);

  { Max, менший за файл: коротке читання, і воно мусить бути саме префіксом. }
  Len := 0;
  Rc := WsmKernelKomoraSettingsRead(@Buffer[0], 64, Len);
  SetLength(Back, Len);
  if Len > 0 then
    Move(Buffer[0], Back[1], Len);
  Check('short read is reported as a short length', (Rc = KmOk) and (Len = 64));
  Check('short read is a prefix of the file', Back = Copy(Big, 1, 64));
end;

{ Збій запису через межу секторів: том лишається відкриваним, вміст старий або
  новий, лічильник не йде назад, наступний запис працює. }
procedure CheckWriteFailures(Torn: Boolean);
var
  Before: array of Byte;
  Boots: QWord;
  Cut, Rc, Done: LongInt;
  Was_, Now_, Old_, New_: AnsiString;
  Generation, Rings: QWord;
begin
  { Лічильник запусків. }
  LoadStateVolume('41', 'canvas=old');
  Before := Copy(BootsImage);
  Cut := 0;
  Done := -1;
  repeat
    SetLength(BootsImage, Length(Before));
    Move(Before[0], BootsImage[0], Length(Before));
    BootsWrites := 0;
    BootsDead := False;
    BootsTorn := Torn;
    BootsFailAt := Cut;
    Check('boots cut opens the volume first',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    Boots := 0;
    Rc := WsmKernelKomoraCountBoot(Boots);
    BootsFailAt := -1;
    if Rc = KmOk then
    begin
      Check('boots cut ' + IntToStr(Cut) + ': success means the new value', Boots = 42);
      Done := Cut;
    end;
    { Том і далі відкривається і приймає записи. }
    Check('boots cut ' + IntToStr(Cut) + ': volume still opens',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    Check('boots cut ' + IntToStr(Cut) + ': state stays writable',
      WsmKernelKomoraStateWritable);
    Boots := 0;
    Check('boots cut ' + IntToStr(Cut) + ': next boot counts',
      (WsmKernelKomoraCountBoot(Boots) = KmOk) and ((Boots = 42) or (Boots = 43)));
    Check('boots cut ' + IntToStr(Cut) + ': settings untouched',
      SettingsText = 'canvas=old');
    Inc(Cut);
  until (Done >= 0) or (Cut > 200);
  Check('boots cut: every write was tried', Done > 5);

  { Налаштування. }
  LoadStateVolume('7', 'canvas=old');
  Before := Copy(BootsImage);
  Old_ := 'canvas=old';
  New_ := 'canvas=new';
  Cut := 0;
  Done := -1;
  repeat
    SetLength(BootsImage, Length(Before));
    Move(Before[0], BootsImage[0], Length(Before));
    BootsWrites := 0;
    BootsDead := False;
    BootsTorn := Torn;
    BootsFailAt := Cut;
    Check('settings cut opens the volume first',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    Rc := WsmKernelKomoraSettingsWrite(@New_[1], Length(New_));
    BootsFailAt := -1;
    if Rc = KmOk then
    begin
      Check('settings cut ' + IntToStr(Cut) + ': success means the new value',
        SettingsText = New_);
      Done := Cut;
    end;
    Check('settings cut ' + IntToStr(Cut) + ': volume still opens',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    Now_ := SettingsText;
    Check('settings cut ' + IntToStr(Cut) + ': old or new, not other',
      (Now_ = Old_) or (Now_ = New_));
    Check('settings cut ' + IntToStr(Cut) + ': write after a cut works',
      WsmKernelKomoraSettingsWrite(@New_[1], Length(New_)) = KmOk);
    Check('settings cut ' + IntToStr(Cut) + ': new value after that',
      SettingsText = New_);
    Boots := 0;
    Check('settings cut ' + IntToStr(Cut) + ': boots counter intact',
      (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 8));
    Inc(Cut);
  until (Done >= 0) or (Cut > 200);
  Check('settings cut: every write was tried', Done > 5);
end;

{ Відмова кожного з трьох бар'єрів PublishSlots: після повторного відкриття
  має бути доступна цілісна стара або нова версія, а повторний запис працює. }
procedure CheckFlushFailures;
var
  Before: array of Byte;
  Boots: QWord;
  Cut, Barriers: LongInt;
  Rc: Integer;
  OldValue, NewValue, CurrentValue, ExpectedValue: AnsiString;
  Generation, Rings: QWord;
begin
  OldValue := 'canvas=old';
  NewValue := 'canvas=new';
  LoadStateVolume('41', OldValue);
  Boots := 0;
  Check('flush test prepares a writable state volume',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 42));
  Before := Copy(BootsImage);

  { Спершу фіксуємо фактичну кількість бар'єрів у звичайному commit. }
  BootsWrites := 0;
  BootsFlushes := 0;
  BootsFailAt := -1;
  BootsFlushFailAt := -1;
  Rc := WsmKernelKomoraSettingsWrite(@NewValue[1], Length(NewValue));
  Barriers := BootsFlushes;
  Check('settings commit completes all three flush barriers',
    (Rc = KmOk) and (Barriers = 3));

  for Cut := 0 to Barriers - 1 do
  begin
    SetLength(BootsImage, Length(Before));
    Move(Before[0], BootsImage[0], Length(Before));
    BootsWrites := 0;
    BootsFlushes := 0;
    BootsFailAt := -1;
    BootsFlushFailAt := Cut;
    BootsDead := False;
    BootsTorn := False;

    Check('flush cut ' + IntToStr(Cut) + ': source opens before commit',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    Rc := WsmKernelKomoraSettingsWrite(@NewValue[1], Length(NewValue));
    Check('flush cut ' + IntToStr(Cut) + ': failed barrier returns I/O error',
      Rc = KmErrIo);
    Check('flush cut ' + IntToStr(Cut) + ': stops at the selected barrier',
      BootsFlushes = Cut + 1);

    BootsFlushFailAt := -1;
    Check('flush cut ' + IntToStr(Cut) + ': volume reopens',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
    CurrentValue := SettingsText;
    Check('flush cut ' + IntToStr(Cut) + ': settings are wholly old or new',
      (CurrentValue = OldValue) or (CurrentValue = NewValue));
    ExpectedValue := CurrentValue;

    Boots := 0;
    Check('flush cut ' + IntToStr(Cut) + ': boot counter remains writable',
      (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 43));
    CurrentValue := SettingsText;
    Check('flush cut ' + IntToStr(Cut) + ': counter commit preserves settings',
      CurrentValue = ExpectedValue);

    Check('flush cut ' + IntToStr(Cut) + ': retry publishes new settings',
      (WsmKernelKomoraSettingsWrite(@NewValue[1], Length(NewValue)) = KmOk) and
      (SettingsText = NewValue));
  end;
  BootsFlushFailAt := -1;
end;

var
  I: LongInt;

begin
  Checks := 0;
  Failures := 0;
  FailLba := -1;
  ReadCalls := 0;
  FillChar(Sectors, SizeOf(Sectors), 0);
  for I := 0 to High(Sectors) do
    FillChar(Sectors[I], SizeOf(TBlockBuffer), I + 1);

  Source.ReadSector := @FakeReadSector;
  Source.Context := @Sectors;
  Source.SectorCount := 16;

  Check('8 sectors become one 4096-byte block',
    WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
  for I := 0 to 7 do
    Check('sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 1)));

  Check('second 4096-byte block is readable',
    WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));
  for I := 0 to 7 do
    Check('second block sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 9)));

  { Failure at each LBA must not publish any part of the 4-KiB block. }
  for I := 0 to 7 do
  begin
    FillChar(Block, SizeOf(Block), $AA);
    FailLba := I;
    ReadCalls := 0;
    Check('rejects failed sector ' + IntToStr(I),
      not WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
    Check('failed sector ' + IntToStr(I) + ' leaves caller buffer unchanged',
      SectorHasByte(Block, 0, SizeOf(Block), $AA));
    Check('stops after failed sector ' + IntToStr(I),
      ReadCalls = I + 1);
  end;
  FailLba := -1;

  Check('rejects a block outside device capacity',
    not WsmKomoraReadBlockFromSectors(@Source, 2, @Block[0]));
  Check('rejects overflowing block number',
    not WsmKomoraReadBlockFromSectors(@Source, High(QWord), @Block[0]));
  Check('rejects missing callback',
    not WsmKomoraReadBlockFromSectors(nil, 0, @Block[0]));
  Check('rejects nil output buffer',
    not WsmKomoraReadBlockFromSectors(@Source, 0, nil));

  Source.SectorCount := 15;
  Check('rejects a truncated final block',
    not WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));

  CheckKomoraFileRead;
  CheckBootsCounter;
  CheckPartitionLookup;
  CheckSettings;
  CheckHome;
  CheckWriteFailures(False);
  CheckWriteFailures(True);
  CheckFlushFailures;

  WriteLn('WSM_KERNEL_KOMORA_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
