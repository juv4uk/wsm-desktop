{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест FAT32 для ESP (#1653): запис дерева, читання назад з SHA-256, довг╕ ╕мена,
  в╕дтворюван╕сть, в╕дмови й кожне окреме пошкодження структури. }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

program wsm_fat32_selftest;

uses
  SysUtils, Classes, wsm_fat32, bazar_sha256;

const
  Sectors = 70000;               { ~34 М╕Б: 1 сектор у кластер╕, >= 65525 кластер╕в }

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

procedure MakeFile(const Path: string; Size: Integer; Seed: Integer);
var
  F: TFileStream;
  B: TBytes;
  I: Integer;
begin
  SetLength(B, Size);
  for I := 0 to Size - 1 do
    B[I] := (I * 7 + Seed * 13 + (I shr 8)) and $FF;
  F := TFileStream.Create(Path, fmCreate);
  try
    if Size > 0 then
      F.WriteBuffer(B[0], Size);
  finally
    F.Free;
  end;
end;

function FileSha(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    Result := Sha256Stream(F);
  finally
    F.Free;
  end;
end;

function Src(const P, F: string): TFatSource;
begin
  Result.Path := P;
  Result.SourceFile := F;
end;

function NewVolume: TMemoryStream;
begin
  Result := TMemoryStream.Create;
  Result.SetSize(Int64(Sectors) * 512);
  FillChar(Result.Memory^, Result.Size, 0);
end;

function SameMem(A, B: TMemoryStream): Boolean;
begin
  Result := (A.Size = B.Size) and CompareMem(A.Memory, B.Memory, A.Size);
end;

function Find(M: TMemoryStream; const Pattern: string; Skip: Integer): Integer;
var
  I, J, Seen: Integer;
  P: PByte;
  Ok: Boolean;
begin
  Result := -1;
  Seen := 0;
  P := PByte(M.Memory);
  for I := 0 to M.Size - Length(Pattern) do
  begin
    Ok := True;
    for J := 1 to Length(Pattern) do
      if P[I + J - 1] <> Ord(Pattern[J]) then
      begin
        Ok := False;
        Break;
      end;
    if Ok then
    begin
      if Seen = Skip then
        Exit(I);
      Inc(Seen);
    end;
  end;
end;

procedure Poke(M: TMemoryStream; At: Integer; Value: Byte);
begin
  PByte(M.Memory)[At] := Value;
end;

function Peek(M: TMemoryStream; At: Integer): Byte;
begin
  Result := PByte(M.Memory)[At];
end;

function Rd32(M: TMemoryStream; At: Integer): LongWord;
begin
  Result := Peek(M, At) or (LongWord(Peek(M, At + 1)) shl 8) or
    (LongWord(Peek(M, At + 2)) shl 16) or (LongWord(Peek(M, At + 3)) shl 24);
end;

procedure Wr32(M: TMemoryStream; At: Integer; V: LongWord);
var
  I: Integer;
begin
  for I := 0 to 3 do
    Poke(M, At + I, (V shr (8 * I)) and $FF);
end;

{ Коп╕я тому з одним пошкодженням; verify ма╓ в╕дхилити. Fix отриму╓ коп╕ю. }
type
  TDamage = procedure(M: TMemoryStream);

var
  Good: TMemoryStream;
  Listing: TFatListings;
  Vid: LongWord;
  Err: string;

function FatStart: Integer; begin Result := 32 * 512; end;
function FatSize: Integer; begin Result := Integer(Rd32(Good, 36)); end;

procedure SetFat(M: TMemoryStream; Cluster, Value: LongWord);
var
  Fs: Integer;
begin
  Fs := Integer(Rd32(M, 36));
  Wr32(M, FatStart + Integer(Cluster) * 4, Value);
  Wr32(M, FatStart + Fs * 512 + Integer(Cluster) * 4, Value);
end;

function FirstClusterOf(M: TMemoryStream; const Short: string): LongWord;
var
  At: Integer;
begin
  At := Find(M, Short, 0);
  Result := (LongWord(Peek(M, At + 20)) or (LongWord(Peek(M, At + 21)) shl 8)) shl 16 or
    (LongWord(Peek(M, At + 26)) or (LongWord(Peek(M, At + 27)) shl 8));
end;

procedure Damage(const Name: string; Fix: TDamage);
var
  C: TMemoryStream;
  L: TFatListings;
  V: LongWord;
  E: string;
begin
  C := TMemoryStream.Create;
  try
    C.SetSize(Good.Size);
    Move(Good.Memory^, C.Memory^, Good.Size);
    Fix(C);
    Check('пошкодження виявлено: ' + Name, not FatVerify(C, 0, Sectors, L, V, E));
    Check('причина названа: ' + Name, E <> '');
  finally
    C.Free;
  end;
end;

procedure D_bootsig(M: TMemoryStream); begin Poke(M, 510, 0); end;
procedure D_sectors(M: TMemoryStream); begin Wr32(M, 32, Sectors - 1); end;
procedure D_spc(M: TMemoryStream); begin Poke(M, 13, 3); end;
procedure D_spc0(M: TMemoryStream); begin Poke(M, 13, 0); end;
procedure D_bps(M: TMemoryStream); begin Poke(M, 12, 4); end;
procedure D_nfats(M: TMemoryStream); begin Poke(M, 16, 1); end;
procedure D_media(M: TMemoryStream); begin Poke(M, 21, $F0); end;
procedure D_rootcl(M: TMemoryStream); begin Wr32(M, 44, 3); end;
procedure D_fsinfoPtr(M: TMemoryStream); begin Poke(M, 48, 2); end;
procedure D_fstype(M: TMemoryStream); begin Poke(M, 82, Ord('X')); end;
procedure D_extsig(M: TMemoryStream); begin Poke(M, 66, 0); end;
procedure D_backup(M: TMemoryStream); begin Poke(M, 6 * 512 + 20, Peek(M, 6 * 512 + 20) xor 1); end;
procedure D_fsinfoSig(M: TMemoryStream); begin Poke(M, 512, 0); end;
procedure D_fsinfoSig2(M: TMemoryStream); begin Poke(M, 512 + 484, 0); end;
procedure D_fsinfoTrail(M: TMemoryStream); begin Poke(M, 512 + 510, 0); end;
procedure D_fsinfoFree(M: TMemoryStream); begin Wr32(M, 512 + 488, 12345); end;
procedure D_fat2(M: TMemoryStream);
begin
  Poke(M, FatStart + Integer(Rd32(M, 36)) * 512 + 4 * 40, 1);
end;
procedure D_fat0(M: TMemoryStream); begin SetFat(M, 0, $0FFFFFF0); end;
procedure D_fat1(M: TMemoryStream); begin SetFat(M, 1, 0); end;
procedure D_chain(M: TMemoryStream); begin SetFat(M, FirstClusterOf(M, 'KERNEL~1   '), 0); end;
procedure D_bad(M: TMemoryStream); begin SetFat(M, FirstClusterOf(M, 'KERNEL~1   '), $0FFFFFF7); end;
procedure D_cross(M: TMemoryStream);
begin
  SetFat(M, FirstClusterOf(M, 'KERNEL~1   '), FirstClusterOf(M, 'BOOTX64 EFI'));
end;
procedure D_cycle(M: TMemoryStream);
var
  C: LongWord;
begin
  C := FirstClusterOf(M, 'KERNEL~1   ');
  SetFat(M, C, C);
end;
procedure D_leak(M: TMemoryStream); begin SetFat(M, Sectors - 2000, $0FFFFFFF); end;
procedure D_lfnsum(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'KERNEL~1   ', 0);
  Poke(M, At - 32 + 13, Peek(M, At - 32 + 13) xor 1);
end;
procedure D_lfnseq(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'KERNEL~1   ', 0);
  Poke(M, At - 32, $45);
end;
procedure D_lfnorphan(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'KERNEL~1   ', 0);
  Poke(M, At, $E5);
end;
procedure D_size(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'KERNEL~1   ', 0);
  Wr32(M, At + 28, Rd32(M, At + 28) + 2000);
end;
procedure D_sizeSmall(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'KERNEL~1   ', 0);
  Wr32(M, At + 28, 10);
end;
procedure D_dotdot(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, '..         ', 0);
  Poke(M, At + 26, 77);
end;
procedure D_dot(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, '.          ', 0);
  Poke(M, At + 26, 77);
end;
procedure D_dirsize(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'EFI        ', 0);
  Wr32(M, At + 28, 4096);
end;
procedure D_emptycl(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'EMPTY   DAT', 0);
  Poke(M, At + 26, 9);
end;
procedure D_afterend(M: TMemoryStream);
var
  At: Integer;
begin
  { запис, що йде п╕сля к╕нцевого нуля в кластер╕ кореня }
  At := Find(M, 'EMPTY   DAT', 0);
  Poke(M, At + 32 * 6, Ord('Z'));
end;
procedure D_rootAsFile(M: TMemoryStream);
var
  At: Integer;
begin
  At := Find(M, 'EFI        ', 0);
  Poke(M, At + 26, 2);
end;

var
  Tmp: string;
  Boot, Kernel, Readme, Long1, Empty, Big: string;
  Srcs, Bad: TFatSources;
  Vol, Vol2, Vol3: TMemoryStream;
  I: Integer;
  Paths: string;
  Found: Boolean;
  VolId: LongWord;
begin
  Total := 0;
  Failed := 0;
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'wsm-fat-selftest-' +
    IntToStr(GetProcessID) + PathDelim;
  if not ForceDirectories(Dir) then
  begin
    WriteLn('не вдалося створити ', Dir);
    Halt(1);
  end;
  Boot := Dir + 'boot.bin';       MakeFile(Boot, 1500, 1);
  Kernel := Dir + 'kernel.bin';   MakeFile(Kernel, 100000, 2);
  Readme := Dir + 'readme.bin';   MakeFile(Readme, 700, 3);
  Long1 := Dir + 'long.bin';      MakeFile(Long1, 5000, 4);
  Empty := Dir + 'empty.bin';     MakeFile(Empty, 0, 5);
  Big := Dir + 'kernel2.bin';     MakeFile(Big, 3333, 6);

  { --- шляхи --- }
  Check('шлях: звичайний', FatValidPath('EFI/BOOT/BOOTX64.EFI', Err));
  Check('шлях: порожн╕й', not FatValidPath('', Err));
  Check('шлях: абсолютний', not FatValidPath('/EFI', Err));
  Check('шлях: к╕нцевий /', not FatValidPath('EFI/', Err));
  Check('шлях: порожн╕й компонент', not FatValidPath('EFI//X', Err));
  Check('шлях: ..', not FatValidPath('EFI/../X', Err));
  Check('шлях: .', not FatValidPath('./X', Err));
  Check('шлях: зворотний слеш', not FatValidPath('EFI\X', Err));
  Check('шлях: двокрапка', not FatValidPath('A:B', Err));
  Check('шлях: з╕рочка', not FatValidPath('A*', Err));
  Check('шлях: проб╕л у к╕нц╕', not FatValidPath('A ', Err));
  Check('шлях: крапка в к╕нц╕', not FatValidPath('A.', Err));
  Check('шлях: кер╕вний символ', not FatValidPath('A' + #1, Err));
  Check('шлях: не-ASCII', not FatValidPath('файл', Err));
  Check('шлях: 256 символ╕в', not FatValidPath(StringOfChar('a', 256), Err));
  Check('шлях: 255 символ╕в', FatValidPath(StringOfChar('a', 255), Err));
  Check('шлях: занадто глибоко',
    not FatValidPath('a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/q', Err));

  { --- запис ╕ читання назад --- }
  SetLength(Srcs, 6);
  Srcs[0] := Src('EFI/BOOT/BOOTX64.EFI', Boot);
  Srcs[1] := Src('kernel-x86_64', Kernel);
  Srcs[2] := Src('kernel-x86_65', Big);
  Srcs[3] := Src('docs/Read Me.txt', Readme);
  Srcs[4] := Src('EMPTY.DAT', Empty);
  Srcs[5] := Src('EFI/boot2/lower.case.file', Long1);
  Good := NewVolume;
  Check('форматування', FatFormat(Good, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  if Err <> '' then WriteLn('  ', Err);
  Check('verify чистого тому', FatVerify(Good, 0, Sectors, Listing, Vid, Err));
  if Err <> '' then WriteLn('  ', Err);
  Check('╕дентиф╕катор тому збережено', Vid = $1234ABCD);
  Paths := '|';
  for I := 0 to High(Listing) do
    Paths := Paths + Listing[I].Path + '|';
  Check('╓ EFI/BOOT/BOOTX64.EFI', Pos('|EFI/BOOT/BOOTX64.EFI|', Paths) > 0);
  Check('╓ довге ╕м''я kernel-x86_64', Pos('|kernel-x86_64|', Paths) > 0);
  Check('╓ kernel-x86_65', Pos('|kernel-x86_65|', Paths) > 0);
  Check('╓ ╕м''я з проб╕лом', Pos('|docs/Read Me.txt|', Paths) > 0);
  Check('╓ нижн╕й рег╕стр з крапками', Pos('|EFI/boot2/lower.case.file|', Paths) > 0);
  Check('╓ порожн╕й файл', Pos('|EMPTY.DAT|', Paths) > 0);
  Check('╓ теки EFI, BOOT, docs', (Pos('|EFI|', Paths) > 0) and (Pos('|EFI/BOOT|', Paths) > 0) and
    (Pos('|docs|', Paths) > 0));
  Check('число запис╕в = 6 файл╕в + 4 теки', Length(Listing) = 10);
  Found := True;
  for I := 0 to High(Listing) do
  begin
    if Listing[I].Path = 'EFI/BOOT/BOOTX64.EFI' then
      Found := Found and (Listing[I].Sha256 = FileSha(Boot)) and (Listing[I].Size = 1500);
    if Listing[I].Path = 'kernel-x86_64' then
      Found := Found and (Listing[I].Sha256 = FileSha(Kernel)) and (Listing[I].Size = 100000);
    if Listing[I].Path = 'kernel-x86_65' then
      Found := Found and (Listing[I].Sha256 = FileSha(Big)) and (Listing[I].Size = 3333);
    if Listing[I].Path = 'docs/Read Me.txt' then
      Found := Found and (Listing[I].Sha256 = FileSha(Readme));
    if Listing[I].Path = 'EFI/boot2/lower.case.file' then
      Found := Found and (Listing[I].Sha256 = FileSha(Long1));
    if Listing[I].Path = 'EMPTY.DAT' then
      Found := Found and (Listing[I].Sha256 = FileSha(Empty)) and (Listing[I].Size = 0);
  end;
  Check('SHA-256 ╕ розм╕ри зб╕гаються з вих╕дними', Found);
  Check('псевдон╕ми ~1 ╕ ~2 р╕зн╕',
    (Find(Good, 'KERNEL~1   ', 0) > 0) and (Find(Good, 'KERNEL~2   ', 0) > 0));
  Check('м╕тка тому записана', Find(Good, 'WSM-ESP    ', 0) > 0);
  Check('м╕тка тому: BPB, резервний BPB ╕ запис у корен╕', Find(Good, 'WSM-ESP    ', 2) > 0);
  { Контрольна сума LFN за еталонним алгоритмом (обчислено окремо). }
  Check('LFN: контрольна сума kernel-x86_64 = 23',
    Peek(Good, Find(Good, 'KERNEL~1   ', 0) - 32 + 13) = 23);
  Check('LFN: контрольна сума Read Me.txt = 107',
    Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 13) = 107);
  { Read Me.txt = 11 символ╕в: дал╕ нуль, а тод╕ $FFFF. }
  Check('LFN: п╕сля ╕мен╕ нуль, дал╕ $FFFF',
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 28) = 0) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 29) = 0) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 30) = $FF) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 31) = $FF));
  { Хв╕ст останнього кластера файла добито нулями, нав╕ть якщо том був заповнений см╕ттям. }
  Vol := NewVolume;
  FillChar(Vol.Memory^, Vol.Size, $AA);
  Check('запис поверх тому з╕ см╕ттям', FatFormat(Vol, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  I := Find(Vol, 'KERNEL~1   ', 0);
  Check('запис поверх см╕ття чита╓ться назад', FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Check('хв╕ст кластера файла нульовий',
    Peek(Vol, (32 + Integer(Rd32(Vol, 36)) * 2 +
      Integer(FirstClusterOf(Vol, 'KERNEL~1   ')) - 2 + 196) * 512 - 1) = 0);
  Vol.Free;

  { --- в╕дтворюван╕сть --- }
  Vol := NewVolume;
  Check('другий запис', FatFormat(Vol, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  Check('однаков╕ входи дають однаков╕ байти', SameMem(Good, Vol));
  Vol2 := NewVolume;
  Check('╕нший volume id', FatFormat(Vol2, 0, Sectors, 'WSM-ESP', $1234ABCE, Srcs, Err));
  Check('╕нший volume id да╓ ╕нш╕ байти', not SameMem(Good, Vol2));
  Vol3 := NewVolume;
  Check('запис з╕ зсувом област╕', FatFormat(Vol3, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  Vol.Free; Vol2.Free; Vol3.Free;

  { --- область з╕ зсувом у потоц╕ --- }
  Vol := TMemoryStream.Create;
  Vol.SetSize(Int64(Sectors + 4096) * 512);
  FillChar(Vol.Memory^, Vol.Size, 0);
  Check('запис у область з╕ зсувом 2 М╕Б',
    FatFormat(Vol, 4096 * 512, Sectors, 'OFFSET', 7, Srcs, Err));
  Check('verify област╕ з╕ зсувом', FatVerify(Vol, 4096 * 512, Sectors, Listing, Vid, Err));
  Check('поза областю н╕чого не записано', (Peek(Vol, 0) = 0) and (Peek(Vol, 4096 * 512 - 1) = 0));
  Check('hidden sectors = LBA початку', Rd32(Vol, 4096 * 512 + 28) = 4096);
  Vol.Free;

  { --- в╕дмови запису --- }
  Vol := NewVolume;
  Check('замала область', not FatFormat(Vol, 0, 20000, 'X', 1, Srcs, Err));
  Check('причина: FAT32', Pos('FAT32', Err) > 0);
  Check('база не кратна сектору', not FatFormat(Vol, 100, Sectors, 'X', 1, Srcs, Err));
  SetLength(Bad, 0);
  Check('порожн╕й наб╕р файл╕в', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  SetLength(Bad, 1);
  Bad[0] := Src('A/B', Boot);
  Bad[0].SourceFile := Dir + 'nope.bin';
  Check('нема вих╕дного файла', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('/abs', Boot);
  Check('абсолютний шлях', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  SetLength(Bad, 2);
  Bad[0] := Src('A', Boot); Bad[1] := Src('A', Readme);
  Check('дубль шляху', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[1] := Src('a', Readme);
  Check('дубль без урахування рег╕стру', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('A', Boot); Bad[1] := Src('A/B', Readme);
  Check('файл ╕ тека з одним ╕менем', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('A/B', Boot); Bad[1] := Src('A', Readme);
  Check('тека ╕ файл з одним ╕менем', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Check('задовга м╕тка', not FatFormat(Vol, 0, Sectors, 'ABCDEFGHIJKL', 1, Srcs, Err));
  Check('недопустима м╕тка', not FatFormat(Vol, 0, Sectors, 'a/b', 1, Srcs, Err));
  SetLength(Bad, 1);
  Bad[0] := Src('HUGE.BIN', Dir + 'huge.bin');
  MakeFile(Dir + 'huge.bin', 1, 1);
  with TFileStream.Create(Dir + 'huge.bin', fmOpenReadWrite) do
  try
    Size := Int64(40) * 1024 * 1024;
  finally
    Free;
  end;
  Check('вм╕ст б╕льший за том', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Check('причина: не вм╕ща╓ться', Pos('не вм╕ща╓ться', Err) > 0);
  Vol.Free;

  { --- кожне пошкодження виявля╓ться --- }
  Damage('п╕дпис 55AA', @D_bootsig);
  Damage('сектор╕в у BPB', @D_sectors);
  Damage('spc не степ╕нь дв╕йки', @D_spc);
  Damage('spc = 0', @D_spc0);
  Damage('байт╕в на сектор', @D_bps);
  Damage('одна коп╕я FAT', @D_nfats);
  Damage('media', @D_media);
  Damage('кор╕нь не 2', @D_rootcl);
  Damage('вказ╕вник FSInfo', @D_fsinfoPtr);
  Damage('тип ФС', @D_fstype);
  Damage('розширений п╕дпис', @D_extsig);
  Damage('резервний сектор', @D_backup);
  Damage('FSInfo п╕дпис 1', @D_fsinfoSig);
  Damage('FSInfo п╕дпис 2', @D_fsinfoSig2);
  Damage('FSInfo п╕дпис 3', @D_fsinfoTrail);
  Damage('FSInfo в╕льн╕', @D_fsinfoFree);
  Damage('друга коп╕я FAT', @D_fat2);
  Damage('FAT[0]', @D_fat0);
  Damage('FAT[1]', @D_fat1);
  Damage('об╕рваний ланцюг', @D_chain);
  Damage('поганий кластер', @D_bad);
  Damage('перехресне посилання', @D_cross);
  Damage('цикл у ланцюз╕', @D_cycle);
  Damage('вит╕к кластера', @D_leak);
  Damage('контрольна сума LFN', @D_lfnsum);
  Damage('порядок LFN', @D_lfnseq);
  Damage('LFN без короткого запису', @D_lfnorphan);
  Damage('розм╕р б╕льший за ланцюг', @D_size);
  Damage('розм╕р менший за ланцюг', @D_sizeSmall);
  Damage('запис .. хибний', @D_dotdot);
  Damage('запис . хибний', @D_dot);
  Damage('розм╕р теки', @D_dirsize);
  Damage('порожн╕й файл з кластером', @D_emptycl);
  Damage('дан╕ п╕сля к╕нця перел╕ку', @D_afterend);
  Damage('тека вказу╓ на кор╕нь', @D_rootAsFile);

  { --- не-том --- }
  Vol := NewVolume;
  Check('нул╕ не ╓ FAT32', not FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Check('закоротка область', not FatVerify(Vol, 0, 10, Listing, Vid, Err));
  Check('база не кратна сектору', not FatVerify(Vol, 7, Sectors, Listing, Vid, Err));
  Vol.Free;
  Vol := TMemoryStream.Create;
  Vol.SetSize(100 * 512);
  Check('пот╕к коротший за область: в╕дмова без винятку',
    not FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Vol.Free;
  Good.Free;

  { --- прибирання --- }
  DeleteFile(Boot); DeleteFile(Kernel); DeleteFile(Readme); DeleteFile(Long1);
  DeleteFile(Empty); DeleteFile(Big); DeleteFile(Dir + 'huge.bin');
  RemoveDir(Dir);

  WriteLn;
  WriteLn('Перев╕рок: ', Total, ', провал╕в: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_FAT32_SELFTEST_OK');
end.
