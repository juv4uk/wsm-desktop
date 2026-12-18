{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест FAT32 для ESP (#1653): запис дерева, читання назад з SHA-256, довг╕ ╕мена,
  в╕дтворюван╕сть, в╕дмови й кожне окреме пошкодження структури. }
{$mode objfpc}{$H+}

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
    Check(#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$D7#$C9#$D1#$D7#$CC#$C5#$CE#$CF': ' + Name, not FatVerify(C, 0, Sectors, L, V, E));
    Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1': ' + Name, E <> '');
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
    WriteLn(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' ', Dir);
    Halt(1);
  end;
  Boot := Dir + 'boot.bin';       MakeFile(Boot, 1500, 1);
  Kernel := Dir + 'kernel.bin';   MakeFile(Kernel, 100000, 2);
  Readme := Dir + 'readme.bin';   MakeFile(Readme, 700, 3);
  Long1 := Dir + 'long.bin';      MakeFile(Long1, 5000, 4);
  Empty := Dir + 'empty.bin';     MakeFile(Empty, 0, 5);
  Big := Dir + 'kernel2.bin';     MakeFile(Big, 3333, 6);

  { --- шляхи --- }
  Check(#$DB#$CC#$D1#$C8': '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', FatValidPath('EFI/BOOT/BOOTX64.EFI', Err));
  Check(#$DB#$CC#$D1#$C8': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', not FatValidPath('', Err));
  Check(#$DB#$CC#$D1#$C8': '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C9#$CA'', not FatValidPath('/EFI', Err));
  Check(#$DB#$CC#$D1#$C8': '#$CB#$A6#$CE#$C3#$C5#$D7#$C9#$CA' /', not FatValidPath('EFI/', Err));
  Check(#$DB#$CC#$D1#$C8': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$CF#$CD#$D0#$CF#$CE#$C5#$CE#$D4'', not FatValidPath('EFI//X', Err));
  Check(#$DB#$CC#$D1#$C8': ..', not FatValidPath('EFI/../X', Err));
  Check(#$DB#$CC#$D1#$C8': .', not FatValidPath('./X', Err));
  Check(#$DB#$CC#$D1#$C8': '#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C9#$CA' '#$D3#$CC#$C5#$DB'', not FatValidPath('EFI\X', Err));
  Check(#$DB#$CC#$D1#$C8': '#$C4#$D7#$CF#$CB#$D2#$C1#$D0#$CB#$C1'', not FatValidPath('A:B', Err));
  Check(#$DB#$CC#$D1#$C8': '#$DA#$A6#$D2#$CF#$DE#$CB#$C1'', not FatValidPath('A*', Err));
  Check(#$DB#$CC#$D1#$C8': '#$D0#$D2#$CF#$C2#$A6#$CC' '#$D5' '#$CB#$A6#$CE#$C3#$A6'', not FatValidPath('A ', Err));
  Check(#$DB#$CC#$D1#$C8': '#$CB#$D2#$C1#$D0#$CB#$C1' '#$D7' '#$CB#$A6#$CE#$C3#$A6'', not FatValidPath('A.', Err));
  Check(#$DB#$CC#$D1#$C8': '#$CB#$C5#$D2#$A6#$D7#$CE#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC'', not FatValidPath('A' + #1, Err));
  Check(#$DB#$CC#$D1#$C8': '#$CE#$C5'-ASCII', not FatValidPath(#$C6#$C1#$CA#$CC'', Err));
  Check(#$DB#$CC#$D1#$C8': 256 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'', not FatValidPath(StringOfChar('a', 256), Err));
  Check(#$DB#$CC#$D1#$C8': 255 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'', FatValidPath(StringOfChar('a', 255), Err));
  Check(#$DB#$CC#$D1#$C8': '#$DA#$C1#$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$CF'',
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
  Check(#$C6#$CF#$D2#$CD#$C1#$D4#$D5#$D7#$C1#$CE#$CE#$D1'', FatFormat(Good, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  if Err <> '' then WriteLn('  ', Err);
  Check('verify '#$DE#$C9#$D3#$D4#$CF#$C7#$CF' '#$D4#$CF#$CD#$D5'', FatVerify(Good, 0, Sectors, Listing, Vid, Err));
  if Err <> '' then WriteLn('  ', Err);
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D4#$CF#$CD#$D5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', Vid = $1234ABCD);
  Paths := '|';
  for I := 0 to High(Listing) do
    Paths := Paths + Listing[I].Path + '|';
  Check(#$A4' EFI/BOOT/BOOTX64.EFI', Pos('|EFI/BOOT/BOOTX64.EFI|', Paths) > 0);
  Check(#$A4' '#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' kernel-x86_64', Pos('|kernel-x86_64|', Paths) > 0);
  Check(#$A4' kernel-x86_65', Pos('|kernel-x86_65|', Paths) > 0);
  Check(#$A4' '#$A6#$CD''''#$D1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$CF#$CD'', Pos('|docs/Read Me.txt|', Paths) > 0);
  Check(#$A4' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2' '#$DA' '#$CB#$D2#$C1#$D0#$CB#$C1#$CD#$C9'', Pos('|EFI/boot2/lower.case.file|', Paths) > 0);
  Check(#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC'', Pos('|EMPTY.DAT|', Paths) > 0);
  Check(#$A4' '#$D4#$C5#$CB#$C9' EFI, BOOT, docs', (Pos('|EFI|', Paths) > 0) and (Pos('|EFI/BOOT|', Paths) > 0) and
    (Pos('|docs|', Paths) > 0));
  Check(#$DE#$C9#$D3#$CC#$CF' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7' = 6 '#$C6#$C1#$CA#$CC#$A6#$D7' + 4 '#$D4#$C5#$CB#$C9'', Length(Listing) = 10);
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
  Check('SHA-256 '#$A6' '#$D2#$CF#$DA#$CD#$A6#$D2#$C9' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CD#$C9'', Found);
  Check(#$D0#$D3#$C5#$D7#$C4#$CF#$CE#$A6#$CD#$C9' ~1 '#$A6' ~2 '#$D2#$A6#$DA#$CE#$A6'',
    (Find(Good, 'KERNEL~1   ', 0) > 0) and (Find(Good, 'KERNEL~2   ', 0) > 0));
  Check(#$CD#$A6#$D4#$CB#$C1' '#$D4#$CF#$CD#$D5' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$C1'', Find(Good, 'WSM-ESP    ', 0) > 0);
  Check(#$CD#$A6#$D4#$CB#$C1' '#$D4#$CF#$CD#$D5': BPB, '#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C9#$CA' BPB '#$A6' '#$DA#$C1#$D0#$C9#$D3' '#$D5' '#$CB#$CF#$D2#$C5#$CE#$A6'', Find(Good, 'WSM-ESP    ', 2) > 0);
  { Контрольна сума LFN за еталонним алгоритмом (обчислено окремо). }
  Check('LFN: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$C1' '#$D3#$D5#$CD#$C1' kernel-x86_64 = 23',
    Peek(Good, Find(Good, 'KERNEL~1   ', 0) - 32 + 13) = 23);
  Check('LFN: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$C1' '#$D3#$D5#$CD#$C1' Read Me.txt = 107',
    Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 13) = 107);
  { Read Me.txt = 11 символ╕в: дал╕ нуль, а тод╕ $FFFF. }
  Check('LFN: '#$D0#$A6#$D3#$CC#$D1' '#$A6#$CD#$C5#$CE#$A6' '#$CE#$D5#$CC#$D8', '#$C4#$C1#$CC#$A6' $FFFF',
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 28) = 0) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 29) = 0) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 30) = $FF) and
    (Peek(Good, Find(Good, 'README~1TXT', 0) - 32 + 31) = $FF));
  { Хв╕ст останнього кластера файла добито нулями, нав╕ть якщо том був заповнений см╕ттям. }
  Vol := NewVolume;
  FillChar(Vol.Memory^, Vol.Size, $AA);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$D4#$CF#$CD#$D5' '#$DA#$A6' '#$D3#$CD#$A6#$D4#$D4#$D1#$CD'', FatFormat(Vol, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  I := Find(Vol, 'KERNEL~1   ', 0);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$D3#$CD#$A6#$D4#$D4#$D1' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'', FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Check(#$C8#$D7#$A6#$D3#$D4' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$C1' '#$C6#$C1#$CA#$CC#$C1' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA'',
    Peek(Vol, (32 + Integer(Rd32(Vol, 36)) * 2 +
      Integer(FirstClusterOf(Vol, 'KERNEL~1   ')) - 2 + 196) * 512 - 1) = 0);
  Vol.Free;

  { --- в╕дтворюван╕сть --- }
  Vol := NewVolume;
  Check(#$C4#$D2#$D5#$C7#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3'', FatFormat(Vol, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  Check(#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$A6' '#$D7#$C8#$CF#$C4#$C9' '#$C4#$C1#$C0#$D4#$D8' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$A6' '#$C2#$C1#$CA#$D4#$C9'', SameMem(Good, Vol));
  Vol2 := NewVolume;
  Check(#$A6#$CE#$DB#$C9#$CA' volume id', FatFormat(Vol2, 0, Sectors, 'WSM-ESP', $1234ABCE, Srcs, Err));
  Check(#$A6#$CE#$DB#$C9#$CA' volume id '#$C4#$C1#$A4' '#$A6#$CE#$DB#$A6' '#$C2#$C1#$CA#$D4#$C9'', not SameMem(Good, Vol2));
  Vol3 := NewVolume;
  Check(#$DA#$C1#$D0#$C9#$D3' '#$DA#$A6' '#$DA#$D3#$D5#$D7#$CF#$CD' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6'', FatFormat(Vol3, 0, Sectors, 'WSM-ESP', $1234ABCD, Srcs, Err));
  Vol.Free; Vol2.Free; Vol3.Free;

  { --- область з╕ зсувом у потоц╕ --- }
  Vol := TMemoryStream.Create;
  Vol.SetSize(Int64(Sectors + 4096) * 512);
  FillChar(Vol.Memory^, Vol.Size, 0);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$D5' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$DA#$A6' '#$DA#$D3#$D5#$D7#$CF#$CD' 2 '#$ED#$A6#$E2'',
    FatFormat(Vol, 4096 * 512, Sectors, 'OFFSET', 7, Srcs, Err));
  Check('verify '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$DA#$A6' '#$DA#$D3#$D5#$D7#$CF#$CD'', FatVerify(Vol, 4096 * 512, Sectors, Listing, Vid, Err));
  Check(#$D0#$CF#$DA#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$C0' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'', (Peek(Vol, 0) = 0) and (Peek(Vol, 4096 * 512 - 1) = 0));
  Check('hidden sectors = LBA '#$D0#$CF#$DE#$C1#$D4#$CB#$D5'', Rd32(Vol, 4096 * 512 + 28) = 4096);
  Vol.Free;

  { --- в╕дмови запису --- }
  Vol := NewVolume;
  Check(#$DA#$C1#$CD#$C1#$CC#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8'', not FatFormat(Vol, 0, 20000, 'X', 1, Srcs, Err));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1': FAT32', Pos('FAT32', Err) > 0);
  Check(#$C2#$C1#$DA#$C1' '#$CE#$C5' '#$CB#$D2#$C1#$D4#$CE#$C1' '#$D3#$C5#$CB#$D4#$CF#$D2#$D5'', not FatFormat(Vol, 100, Sectors, 'X', 1, Srcs, Err));
  SetLength(Bad, 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$C6#$C1#$CA#$CC#$A6#$D7'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  SetLength(Bad, 1);
  Bad[0] := Src('A/B', Boot);
  Bad[0].SourceFile := Dir + 'nope.bin';
  Check(#$CE#$C5#$CD#$C1' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('/abs', Boot);
  Check(#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  SetLength(Bad, 2);
  Bad[0] := Src('A', Boot); Bad[1] := Src('A', Readme);
  Check(#$C4#$D5#$C2#$CC#$D8' '#$DB#$CC#$D1#$C8#$D5'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[1] := Src('a', Readme);
  Check(#$C4#$D5#$C2#$CC#$D8' '#$C2#$C5#$DA' '#$D5#$D2#$C1#$C8#$D5#$D7#$C1#$CE#$CE#$D1' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('A', Boot); Bad[1] := Src('A/B', Readme);
  Check(#$C6#$C1#$CA#$CC' '#$A6' '#$D4#$C5#$CB#$C1' '#$DA' '#$CF#$C4#$CE#$C9#$CD' '#$A6#$CD#$C5#$CE#$C5#$CD'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Bad[0] := Src('A/B', Boot); Bad[1] := Src('A', Readme);
  Check(#$D4#$C5#$CB#$C1' '#$A6' '#$C6#$C1#$CA#$CC' '#$DA' '#$CF#$C4#$CE#$C9#$CD' '#$A6#$CD#$C5#$CE#$C5#$CD'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Check(#$DA#$C1#$C4#$CF#$D7#$C7#$C1' '#$CD#$A6#$D4#$CB#$C1'', not FatFormat(Vol, 0, Sectors, 'ABCDEFGHIJKL', 1, Srcs, Err));
  Check(#$CE#$C5#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C1' '#$CD#$A6#$D4#$CB#$C1'', not FatFormat(Vol, 0, Sectors, 'a/b', 1, Srcs, Err));
  SetLength(Bad, 1);
  Bad[0] := Src('HUGE.BIN', Dir + 'huge.bin');
  MakeFile(Dir + 'huge.bin', 1, 1);
  with TFileStream.Create(Dir + 'huge.bin', fmOpenReadWrite) do
  try
    Size := Int64(40) * 1024 * 1024;
  finally
    Free;
  end;
  Check(#$D7#$CD#$A6#$D3#$D4' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$D4#$CF#$CD'', not FatFormat(Vol, 0, Sectors, 'X', 1, Bad, Err));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1': '#$CE#$C5' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1'', Pos(#$CE#$C5' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1'', Err) > 0);
  Vol.Free;

  { --- кожне пошкодження виявля╓ться --- }
  Damage(#$D0#$A6#$C4#$D0#$C9#$D3' 55AA', @D_bootsig);
  Damage(#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7' '#$D5' BPB', @D_sectors);
  Damage('spc '#$CE#$C5' '#$D3#$D4#$C5#$D0#$A6#$CE#$D8' '#$C4#$D7#$A6#$CA#$CB#$C9'', @D_spc);
  Damage('spc = 0', @D_spc0);
  Damage(#$C2#$C1#$CA#$D4#$A6#$D7' '#$CE#$C1' '#$D3#$C5#$CB#$D4#$CF#$D2'', @D_bps);
  Damage(#$CF#$C4#$CE#$C1' '#$CB#$CF#$D0#$A6#$D1' FAT', @D_nfats);
  Damage('media', @D_media);
  Damage(#$CB#$CF#$D2#$A6#$CE#$D8' '#$CE#$C5' 2', @D_rootcl);
  Damage(#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' FSInfo', @D_fsinfoPtr);
  Damage(#$D4#$C9#$D0' '#$E6#$F3'', @D_fstype);
  Damage(#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'', @D_extsig);
  Damage(#$D2#$C5#$DA#$C5#$D2#$D7#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', @D_backup);
  Damage('FSInfo '#$D0#$A6#$C4#$D0#$C9#$D3' 1', @D_fsinfoSig);
  Damage('FSInfo '#$D0#$A6#$C4#$D0#$C9#$D3' 2', @D_fsinfoSig2);
  Damage('FSInfo '#$D0#$A6#$C4#$D0#$C9#$D3' 3', @D_fsinfoTrail);
  Damage('FSInfo '#$D7#$A6#$CC#$D8#$CE#$A6'', @D_fsinfoFree);
  Damage(#$C4#$D2#$D5#$C7#$C1' '#$CB#$CF#$D0#$A6#$D1' FAT', @D_fat2);
  Damage('FAT[0]', @D_fat0);
  Damage('FAT[1]', @D_fat1);
  Damage(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CC#$C1#$CE#$C3#$C0#$C7'', @D_chain);
  Damage(#$D0#$CF#$C7#$C1#$CE#$C9#$CA' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2'', @D_bad);
  Damage(#$D0#$C5#$D2#$C5#$C8#$D2#$C5#$D3#$CE#$C5' '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1'', @D_cross);
  Damage(#$C3#$C9#$CB#$CC' '#$D5' '#$CC#$C1#$CE#$C3#$C0#$DA#$A6'', @D_cycle);
  Damage(#$D7#$C9#$D4#$A6#$CB' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$C1'', @D_leak);
  Damage(#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$C1' '#$D3#$D5#$CD#$C1' LFN', @D_lfnsum);
  Damage(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' LFN', @D_lfnseq);
  Damage('LFN '#$C2#$C5#$DA' '#$CB#$CF#$D2#$CF#$D4#$CB#$CF#$C7#$CF' '#$DA#$C1#$D0#$C9#$D3#$D5'', @D_lfnorphan);
  Damage(#$D2#$CF#$DA#$CD#$A6#$D2' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CC#$C1#$CE#$C3#$C0#$C7'', @D_size);
  Damage(#$D2#$CF#$DA#$CD#$A6#$D2' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$DA#$C1' '#$CC#$C1#$CE#$C3#$C0#$C7'', @D_sizeSmall);
  Damage(#$DA#$C1#$D0#$C9#$D3' .. '#$C8#$C9#$C2#$CE#$C9#$CA'', @D_dotdot);
  Damage(#$DA#$C1#$D0#$C9#$D3' . '#$C8#$C9#$C2#$CE#$C9#$CA'', @D_dot);
  Damage(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D4#$C5#$CB#$C9'', @D_dirsize);
  Damage(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$DA' '#$CB#$CC#$C1#$D3#$D4#$C5#$D2#$CF#$CD'', @D_emptycl);
  Damage(#$C4#$C1#$CE#$A6' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$A6#$CE#$C3#$D1' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5'', @D_afterend);
  Damage(#$D4#$C5#$CB#$C1' '#$D7#$CB#$C1#$DA#$D5#$A4' '#$CE#$C1' '#$CB#$CF#$D2#$A6#$CE#$D8'', @D_rootAsFile);

  { --- не-том --- }
  Vol := NewVolume;
  Check(#$CE#$D5#$CC#$A6' '#$CE#$C5' '#$A4' FAT32', not FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Check(#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8'', not FatVerify(Vol, 0, 10, Listing, Vid, Err));
  Check(#$C2#$C1#$DA#$C1' '#$CE#$C5' '#$CB#$D2#$C1#$D4#$CE#$C1' '#$D3#$C5#$CB#$D4#$CF#$D2#$D5'', not FatVerify(Vol, 7, Sectors, Listing, Vid, Err));
  Vol.Free;
  Vol := TMemoryStream.Create;
  Vol.SetSize(100 * 512);
  Check(#$D0#$CF#$D4#$A6#$CB' '#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA' '#$DA#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$C2#$C5#$DA' '#$D7#$C9#$CE#$D1#$D4#$CB#$D5'',
    not FatVerify(Vol, 0, Sectors, Listing, Vid, Err));
  Vol.Free;
  Good.Free;

  { --- прибирання --- }
  DeleteFile(Boot); DeleteFile(Kernel); DeleteFile(Readme); DeleteFile(Long1);
  DeleteFile(Empty); DeleteFile(Big); DeleteFile(Dir + 'huge.bin');
  RemoveDir(Dir);

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Total, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_FAT32_SELFTEST_OK');
end.
