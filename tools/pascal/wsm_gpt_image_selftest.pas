{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест запису й перевірки GPT у файл-образі (#1653): вектори CRC32 і GUID,
  відтворюваність, відмови для пристроїв і некоректних записів, кожне окреме
  пошкодження структури має бути виявлене. }
{$mode objfpc}{$H+}

program wsm_gpt_image_selftest;

uses
  SysUtils, Classes, wsm_gpt_image
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF}
  ;

const
  MiB = Int64(1024) * 1024;

var
  Total, Failed: LongInt;
  Dir: string;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

function Bytes(const S: string): TBytes;
var
  I: Integer;
begin
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I - 1] := Ord(S[I]);
end;

function ReadAt(const Path: string; Pos: Int64; Count: Integer): TBytes;
var
  F: TFileStream;
begin
  SetLength(Result, Count);
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    F.Seek(Pos, soBeginning);
    F.ReadBuffer(Result[0], Count);
  finally
    F.Free;
  end;
end;

function SameBytes(const A, B: TBytes): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  if not Result then
    Exit;
  for I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit(False);
end;

procedure PatchByte(const Path: string; Pos: Int64; Value: Byte);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenReadWrite or fmShareDenyNone);
  try
    F.Seek(Pos, soBeginning);
    F.WriteBuffer(Value, 1);
  finally
    F.Free;
  end;
end;

function CopyFileTo(const Src, Dst: string): Boolean;
var
  A, B: TFileStream;
begin
  A := TFileStream.Create(Src, fmOpenRead or fmShareDenyNone);
  try
    B := TFileStream.Create(Dst, fmCreate);
    try
      B.CopyFrom(A, A.Size);
    finally
      B.Free;
    end;
  finally
    A.Free;
  end;
  Result := True;
end;

{ Копія чистого образу з одним зіпсованим байтом: перевірка має відхилити. }
procedure Corrupt(const Good, Name: string; Pos: Int64; Xor_: Byte);
var
  Copy_: string;
  Old: TBytes;
  S: TGptSummary;
  Err: string;
begin
  Copy_ := Dir + 'c-' + Name + '.img';
  CopyFileTo(Good, Copy_);
  Old := ReadAt(Copy_, Pos, 1);
  PatchByte(Copy_, Pos, Old[0] xor Xor_);
  Check('пошкодження виявлено: ' + Name, not GptVerifyImage(Copy_, S, Err));
  Check('причина названа: ' + Name, Err <> '');
  DeleteFile(Copy_);
end;

var
  Entries, Bad: TGptEntries;
  Err: string;
  Good, Other, Same: string;
  Victim, LinkPath, PublicDir: string;
  S: TGptSummary;
  Size, TotalSec: Int64;
  Head, Tail: TBytes;
  F: TFileStream;
  I: Integer;
  Sizes: array[0..2] of Int64;
begin
  Total := 0;
  Failed := 0;
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'wsm-gpt-selftest-' +
    IntToStr(GetProcessID) + PathDelim;
  if not ForceDirectories(Dir) then
  begin
    WriteLn('не вдалося створити ', Dir);
    Halt(1);
  end;

  { --- примітиви --- }
  Check('CRC32("123456789") = CBF43926', GptCrc32(Bytes('123456789'), 0, 9) = LongWord($CBF43926));
  Check('CRC32 порожнього = 0', GptCrc32(Bytes(''), 0, 0) = 0);
  Check('GUID детермінований', GptDerivedGuid('s', 'esp') = GptDerivedGuid('s', 'esp'));
  Check('GUID залежить від seed', GptDerivedGuid('s', 'esp') <> GptDerivedGuid('t', 'esp'));
  Check('GUID залежить від ролі', GptDerivedGuid('s', 'esp') <> GptDerivedGuid('s', 'bazar'));
  Check('GUID версії 4 і варіанта RFC 4122',
    (Copy(GptDerivedGuid('s', 'x'), 15, 1) = '4') and
    (Pos(Copy(GptDerivedGuid('s', 'x'), 20, 1), '89AB') > 0));
  Check('довжина GUID 36', Length(GptDerivedGuid('s', 'x')) = 36);

  { --- відмови для шляхів --- }
  Check('відмова: /dev/sda', GptPathRefusal('/dev/sda') <> '');
  Check('відмова: /dev/nvme0n1', GptPathRefusal('/dev/nvme0n1') <> '');
  Check('відмова: /dev/loop0', GptPathRefusal('/dev/loop0') <> '');
  Check('відмова: /proc/self/mem', GptPathRefusal('/proc/self/mem') <> '');
  Check('відмова: /sys/block/sda', GptPathRefusal('/sys/block/sda') <> '');
  Check('відмова: \\.\PhysicalDrive0', GptPathRefusal('\\.\PhysicalDrive0') <> '');
  Check('відмова: //./PhysicalDrive0', GptPathRefusal('//./PhysicalDrive0') <> '');
  Check('відмова: порожній шлях', GptPathRefusal('') <> '');
  Check('відмова: регістр /DEV/sda', GptPathRefusal('/DEV/sda') <> '');
  Check('дозволено: звичайний шлях', GptPathRefusal(Dir + 'x.img') = '');

  { --- розкладка --- }
  Size := 128 * MiB;
  Check('розкладка за замовчуванням',
    GptDefaultLayout(Size, 64, 'seed-1', Entries, Err));
  Check('два розділи', Length(Entries) = 2);
  Check('ESP з 2048', (Entries[0].FirstLba = 2048) and (Entries[0].TypeGuid = GuidEsp));
  Check('ESP 64 МіБ = 131072 секторів', Entries[0].LastLba - Entries[0].FirstLba + 1 = 131072);
  Check('/bazar одразу після ESP', Entries[1].FirstLba = Entries[0].LastLba + 1);
  TotalSec := Size div 512;
  Check('/bazar до останнього корисного LBA', Entries[1].LastLba = QWord(TotalSec - 34));
  Check('розкладка: замалий образ', not GptDefaultLayout(32 * MiB, 64, 's', Bad, Err));
  Check('розкладка: некратний 512', not GptDefaultLayout(128 * MiB + 1, 64, 's', Bad, Err));
  Check('розкладка: ESP замалий', not GptDefaultLayout(Size, 8, 's', Bad, Err));
  Check('розкладка: ESP займає весь образ', not GptDefaultLayout(Size, 4000, 's', Bad, Err));

  { --- запис і перевірка --- }
  Good := Dir + 'good.img';
  Check('запис образу', GptWriteImage(Good, Size, 'seed-1', Entries, Err));
  Check('образ має заявлений розмір', FileExists(Good) and (ReadAt(Good, Size - 1, 1)[0] = 0));
  F := TFileStream.Create(Good, fmOpenRead or fmShareDenyNone);
  try
    Check('довжина файлу = розмір', F.Size = Size);
  finally
    F.Free;
  end;
  Check('.partial прибрано',
    not FileExists(Good + '.partial') and not DirectoryExists(Good + '.partial'));
  Check('перевірка чистого образу', GptVerifyImage(Good, S, Err));
  Check('у підсумку 2 розділи', Length(S.Entries) = 2);
  Check('підсумок: ім''я ESP', S.Entries[0].Name = 'wsm-esp');
  Check('підсумок: ім''я bazar', S.Entries[1].Name = 'wsm-bazar');
  Check('підсумок: тип bazar', S.Entries[1].TypeGuid = GuidLinuxData);
  Check('підсумок: GUID диска з seed', S.DiskGuid = GptDerivedGuid('seed-1', 'disk'));
  Check('підсумок: сектори', S.TotalSectors = QWord(TotalSec));
  Check('підсумок: унікальні GUID з seed',
    (S.Entries[0].UniqueGuid = GptDerivedGuid('seed-1', 'esp')) and
    (S.Entries[1].UniqueGuid = GptDerivedGuid('seed-1', 'bazar')));

{$IFDEF LINUX}
  { O_NOFOLLOW має відмовити ще під час open, до першого читання. }
  LinkPath := Dir + 'good-link.img';
  Check('символьне посилання створене',
    fpSymlink(PChar(Good), PChar(LinkPath)) = 0);
  Check('verify відхиляє символьне посилання',
    not GptVerifyImage(LinkPath, S, Err));
  fpUnlink(PChar(LinkPath));

  { Кінцева назва, зайнята symlink, не повинна бути замінена hard-link публікацією. }
  Victim := Dir + 'victim.img';
  Check('копія файла-жертви створена', CopyFileTo(Good, Victim));
  LinkPath := Dir + 'target-link.img';
  Check('symlink у позиції кінцевої цілі створене',
    fpSymlink(PChar(Victim), PChar(LinkPath)) = 0);
  Check('writer відмовляє для symlink-кінцевої цілі',
    not GptWriteImage(LinkPath, Size, 'seed-target-link', Entries, Err));
  Check('кінцева symlink-ціль лишилася на місці й дивиться на незмінений файл',
    FileExists(LinkPath) and
    SameBytes(ReadAt(LinkPath, 0, 34 * 512), ReadAt(Good, 0, 34 * 512)) and
    SameBytes(ReadAt(LinkPath, Size - 33 * 512, 33 * 512),
      ReadAt(Good, Size - 33 * 512, 33 * 512)));
  fpUnlink(PChar(LinkPath));

  { Сторонній файл не можна відкрити через підкладений .partial symlink. }
  LinkPath := Dir + 'linked.img.partial';
  Check('symlink у позиції staging створене',
    fpSymlink(PChar(Victim), PChar(LinkPath)) = 0);
  Check('writer відхиляє staging symlink',
    not GptWriteImage(Dir + 'linked.img', Size, 'seed-link', Entries, Err));
  Check('staging symlink не змінив файл-жертву',
    SameBytes(ReadAt(Victim, 0, 34 * 512), ReadAt(Good, 0, 34 * 512)) and
    SameBytes(ReadAt(Victim, Size - 33 * 512, 33 * 512),
      ReadAt(Good, Size - 33 * 512, 33 * 512)));
  Check('staging symlink не створив кінцевий образ',
    not FileExists(Dir + 'linked.img'));
  fpUnlink(PChar(LinkPath));
  DeleteFile(Victim);
{$ENDIF}

  { --- відтворюваність --- }
  Same := Dir + 'same.img';
  Check('запис того самого вдруге', GptWriteImage(Same, Size, 'seed-1', Entries, Err));
  Check('голова образу однакова', SameBytes(ReadAt(Good, 0, 34 * 512), ReadAt(Same, 0, 34 * 512)));
  Check('хвіст образу однаковий',
    SameBytes(ReadAt(Good, Size - 33 * 512, 33 * 512), ReadAt(Same, Size - 33 * 512, 33 * 512)));
  Check('seed 2: розкладка', GptDefaultLayout(Size, 64, 'seed-2', Bad, Err));
  Other := Dir + 'other.img';
  Check('seed 2: запис', GptWriteImage(Other, Size, 'seed-2', Bad, Err));
  Check('інший seed дає інший образ',
    not SameBytes(ReadAt(Good, 0, 34 * 512), ReadAt(Other, 0, 34 * 512)));

  { --- відмови запису --- }
  Check('не перезаписує існуючий', not GptWriteImage(Good, Size, 'seed-1', Entries, Err));
  Check('причина: ціль зайнята', Pos('цілі', Err) > 0);
  Check('наявний образ не змінився',
    SameBytes(ReadAt(Good, 0, 34 * 512), ReadAt(Same, 0, 34 * 512)) and
    SameBytes(ReadAt(Good, Size - 33 * 512, 33 * 512),
      ReadAt(Same, Size - 33 * 512, 33 * 512)));
  Check('staging після відмови прибрано', not DirectoryExists(Good + '.partial'));
  Check('пристрій: відмова без файлів', not GptWriteImage('/dev/null', Size, 's', Entries, Err));
  Check('пристрій: /dev/sdz не створено', not FileExists('/dev/sdz') and
    not GptWriteImage('/dev/sdz', Size, 's', Entries, Err));
  Check('.partial уже існує: відмова',
    (CopyFileTo(Good, Dir + 'p.img.partial')) and
    (not GptWriteImage(Dir + 'p.img', Size, 'seed-1', Entries, Err)) and
    (not FileExists(Dir + 'p.img')));
  Check('каталог не існує: відмова',
    not GptWriteImage(Dir + 'nodir' + PathDelim + 'x.img', Size, 'seed-1', Entries, Err));
  Check('замалий розмір: відмова', not GptWriteImage(Dir + 'small.img', 32 * MiB, 's', Entries, Err));
  Check('некратний розмір: відмова', not GptWriteImage(Dir + 'odd.img', Size + 1, 's', Entries, Err));
  Check('після відмов нічого не лишилось',
    (not FileExists(Dir + 'small.img')) and (not FileExists(Dir + 'odd.img')) and
    (not FileExists(Dir + 'small.img.partial')) and (not FileExists(Dir + 'odd.img.partial')));
{$IFDEF LINUX}
  { Остаточний компонент шляху каталогу не може бути symlink. }
  LinkPath := Dir + 'parent-link';
  Check('symlink батьківської теки створено',
    fpSymlink(PChar(Dir), PChar(LinkPath)) = 0);
  Check('writer відмовляє через symlink батьківської теки',
    not GptWriteImage(LinkPath + PathDelim + 'via-link.img', Size, 's', Entries, Err));
  Check('за symlink-батьком кінцевого образу не створено',
    not FileExists(Dir + 'via-link.img'));
  fpUnlink(PChar(LinkPath));

  PublicDir := Dir + 'shared';
  Check('спільну теку створено', ForceDirectories(PublicDir));
  Check('спільні права виставлено', fpChmod(PChar(PublicDir), TMode($1FF)) = 0);
  Check('writer відмовляє у спільній теці без sticky bit',
    not GptWriteImage(PublicDir + PathDelim + 'image.img', Size, 's', Entries, Err));
  Check('у спільній теці не створено staging',
    not DirectoryExists(PublicDir + PathDelim + 'image.img.partial'));
  fpChmod(PChar(PublicDir), TMode($1C0));
  RemoveDir(PublicDir);

  { Битий символьний зв'язок: запис через нього створив би файл деінде. }
  Check('битий symlink: відмова',
    (fpSymlink(PChar(Dir + 'elsewhere.img'), PChar(Dir + 'dangling.img')) = 0) and
    (not GptWriteImage(Dir + 'dangling.img', Size, 's', Entries, Err)) and
    (not FileExists(Dir + 'elsewhere.img')));
{$ENDIF}

  { --- некоректні записи --- }
  SetLength(Bad, 2);
  Bad[0] := Entries[0];
  Bad[1] := Entries[1];
  Bad[1].FirstLba := Bad[0].LastLba;          { перекриття, і не вирівняно }
  Check('записи: перекриття', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].LastLba := QWord(TotalSec);          { поза корисною областю }
  Check('записи: за межею', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].LastLba := Bad[1].FirstLba - 1;
  Check('записи: кінець до початку', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].FirstLba := Bad[1].FirstLba + 1;
  Check('записи: не вирівняно', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].UniqueGuid := Bad[0].UniqueGuid;
  Check('записи: однакові GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].UniqueGuid := '00000000-0000-0000-0000-000000000000';
  Check('записи: нульовий GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].TypeGuid := 'not-a-guid';
  Check('записи: сміття замість GUID типу', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].TypeGuid := 'ZZ2A7328-F81F-11D2-BA4B-00A0C93EC93B';
  Check('записи: не-hex у GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].Name := '';
  Check('записи: порожнє ім''я', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := StringOfChar('x', 37);
  Check('записи: задовге ім''я', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := 'нота';
  Check('записи: не-ASCII ім''я', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := 'a' + #9 + 'b';
  Check('записи: керівний символ в імені', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  SetLength(Bad, 0);
  Check('записи: порожній набір', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Check('записи: коректні проходять', GptValidateEntries(QWord(TotalSec), Entries, Err));

  { --- кожне пошкодження виявляється --- }
  Corrupt(Good, 'mbr-sig', 510, $FF);
  Corrupt(Good, 'mbr-type', 446 + 4, $01);
  Corrupt(Good, 'mbr-size', 446 + 12, $01);
  Corrupt(Good, 'mbr-extra-part', 446 + 16, $01);
  Corrupt(Good, 'mbr-boot-code', 0, $01);
  Corrupt(Good, 'hdr-sig', 512, $01);
  Corrupt(Good, 'hdr-rev', 512 + 10, $01);
  Corrupt(Good, 'hdr-crc', 512 + 16, $01);
  Corrupt(Good, 'hdr-myLBA', 512 + 24, $01);
  Corrupt(Good, 'hdr-altLBA', 512 + 32, $01);
  Corrupt(Good, 'hdr-first-usable', 512 + 40, $01);
  Corrupt(Good, 'hdr-disk-guid', 512 + 56, $01);
  Corrupt(Good, 'hdr-entries-lba', 512 + 72, $01);
  Corrupt(Good, 'hdr-table-crc', 512 + 88, $01);
  Corrupt(Good, 'hdr-reserved', 512 + 20, $01);
  Corrupt(Good, 'table-first-entry', 1024 + 32, $01);
  Corrupt(Good, 'table-entry-name', 1024 + 56, $01);
  Corrupt(Good, 'table-unused-entry', 1024 + 5 * 128 + 3, $01);
  Corrupt(Good, 'backup-table', Size - 33 * 512 + 32, $01);
  Corrupt(Good, 'backup-hdr-sig', Size - 512, $01);
  Corrupt(Good, 'backup-hdr-crc', Size - 512 + 16, $01);
  Corrupt(Good, 'backup-hdr-guid', Size - 512 + 56, $01);
  Corrupt(Good, 'backup-hdr-myLBA', Size - 512 + 24, $01);

  { --- перевірка відхиляє неповний файл і не-файли --- }
  CopyFileTo(Good, Dir + 'trunc.img');
  F := TFileStream.Create(Dir + 'trunc.img', fmOpenReadWrite or fmShareDenyNone);
  try
    F.Size := Size - 512;
  finally
    F.Free;
  end;
  Check('обрізаний образ відхилено', not GptVerifyImage(Dir + 'trunc.img', S, Err));
  F := TFileStream.Create(Dir + 'odd2.img', fmCreate);
  try
    F.Size := Size + 100;
  finally
    F.Free;
  end;
  Check('некратний розмір відхилено', not GptVerifyImage(Dir + 'odd2.img', S, Err));
  F := TFileStream.Create(Dir + 'zero.img', fmCreate);
  try
    F.Size := Size;
  finally
    F.Free;
  end;
  Check('образ з нулів відхилено', not GptVerifyImage(Dir + 'zero.img', S, Err));
  Check('директорія відхилена', not GptVerifyImage(Dir, S, Err));
  Check('verify відмовляє пристрою', not GptVerifyImage('/dev/null', S, Err));
  Check('verify: файла нема', not GptVerifyImage(Dir + 'nope.img', S, Err));

  { --- перевірка ловить некоректні таблиці з правильними CRC --- }
  SetLength(Bad, 2);
  Bad[0] := Entries[0];
  Bad[1] := Entries[1];
  Bad[1].FirstLba := Bad[0].FirstLba;        { перекриття з чинними CRC }
  GptBuildTables(QWord(TotalSec), GptDerivedGuid('x', 'disk'), Bad, Head, Tail);
  F := TFileStream.Create(Dir + 'overlap.img', fmCreate);
  try
    F.Size := Size;
    F.Seek(0, soBeginning);
    F.WriteBuffer(Head[0], Length(Head));
    F.Seek(Size - Length(Tail), soBeginning);
    F.WriteBuffer(Tail[0], Length(Tail));
  finally
    F.Free;
  end;
  Check('перекриття з чинними CRC відхилено', not GptVerifyImage(Dir + 'overlap.img', S, Err));
  Check('причина: перекриваються', Pos('перекриваються', Err) > 0);

  Bad[1] := Entries[1];
  Bad[1].LastLba := QWord(TotalSec) + 5;     { поза диском з чинними CRC }
  GptBuildTables(QWord(TotalSec), GptDerivedGuid('x', 'disk'), Bad, Head, Tail);
  F := TFileStream.Create(Dir + 'beyond.img', fmCreate);
  try
    F.Size := Size;
    F.Seek(0, soBeginning);
    F.WriteBuffer(Head[0], Length(Head));
    F.Seek(Size - Length(Tail), soBeginning);
    F.WriteBuffer(Tail[0], Length(Tail));
  finally
    F.Free;
  end;
  Check('межі поза диском з чинними CRC відхилено', not GptVerifyImage(Dir + 'beyond.img', S, Err));

  { --- різні розміри образу --- }
  Sizes[0] := 64 * MiB;
  Sizes[1] := 200 * MiB + 512 * 7;
  Sizes[2] := 1024 * MiB;
  for I := 0 to High(Sizes) do
  begin
    Check('розкладка ' + IntToStr(I), GptDefaultLayout(Sizes[I], 16, 'sz', Entries, Err));
    Check('запис ' + IntToStr(I), GptWriteImage(Dir + 'sz' + IntToStr(I) + '.img',
      Sizes[I], 'sz', Entries, Err));
    Check('перевірка ' + IntToStr(I), GptVerifyImage(Dir + 'sz' + IntToStr(I) + '.img', S, Err));
    Check('край корисної області ' + IntToStr(I),
      S.Entries[1].LastLba = S.LastUsable);
  end;

  { прибирання: тека створена цим процесом }
  for I := 0 to 2 do
    DeleteFile(Dir + 'sz' + IntToStr(I) + '.img');
  DeleteFile(Good); DeleteFile(Same); DeleteFile(Other);
  DeleteFile(Dir + 'p.img.partial'); DeleteFile(Dir + 'linked.img');
  DeleteFile(Dir + 'linked.img.partial'); DeleteFile(Dir + 'victim.img');
  DeleteFile(Dir + 'target-link.img'); DeleteFile(Dir + 'good-link.img');
  DeleteFile(Dir + 'parent-link'); DeleteFile(Dir + 'trunc.img');
  DeleteFile(Dir + 'odd2.img'); DeleteFile(Dir + 'zero.img');
  DeleteFile(Dir + 'overlap.img'); DeleteFile(Dir + 'beyond.img');
  DeleteFile(Dir + 'dangling.img');
  RemoveDir(Dir);

  WriteLn;
  WriteLn('Перевірок: ', Total, ', провалів: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_GPT_IMAGE_SELFTEST_OK');
end.
