{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест запису й перев╕рки GPT у файл-образ╕ (#1653): вектори CRC32 ╕ GUID,
  в╕дтворюван╕сть, в╕дмови для пристро╖в ╕ некоректних запис╕в, кожне окреме
  пошкодження структури ма╓ бути виявлене. }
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

{ Коп╕я чистого образу з одним з╕псованим байтом: перев╕рка ма╓ в╕дхилити. }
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
  Check(#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$D7#$C9#$D1#$D7#$CC#$C5#$CE#$CF': ' + Name, not GptVerifyImage(Copy_, S, Err));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1': ' + Name, Err <> '');
  DeleteFile(Copy_);
end;

var
  Entries, Bad: TGptEntries;
  Err: string;
  Good, Other, Same: string;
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
    WriteLn(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' ', Dir);
    Halt(1);
  end;

  { --- прим╕тиви --- }
  Check('CRC32("123456789") = CBF43926', GptCrc32(Bytes('123456789'), 0, 9) = LongWord($CBF43926));
  Check('CRC32 '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' = 0', GptCrc32(Bytes(''), 0, 0) = 0);
  Check('GUID '#$C4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$C9#$CA'', GptDerivedGuid('s', 'esp') = GptDerivedGuid('s', 'esp'));
  Check('GUID '#$DA#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$D7#$A6#$C4' seed', GptDerivedGuid('s', 'esp') <> GptDerivedGuid('t', 'esp'));
  Check('GUID '#$DA#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$D7#$A6#$C4' '#$D2#$CF#$CC#$A6'', GptDerivedGuid('s', 'esp') <> GptDerivedGuid('s', 'bazar'));
  Check('GUID '#$D7#$C5#$D2#$D3#$A6#$A7' 4 '#$A6' '#$D7#$C1#$D2#$A6#$C1#$CE#$D4#$C1' RFC 4122',
    (Copy(GptDerivedGuid('s', 'x'), 15, 1) = '4') and
    (Pos(Copy(GptDerivedGuid('s', 'x'), 20, 1), '89AB') > 0));
  Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' GUID 36', Length(GptDerivedGuid('s', 'x')) = 36);

  { --- в╕дмови для шлях╕в --- }
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': /dev/sda', GptPathRefusal('/dev/sda') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': /dev/nvme0n1', GptPathRefusal('/dev/nvme0n1') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': /dev/loop0', GptPathRefusal('/dev/loop0') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': /proc/self/mem', GptPathRefusal('/proc/self/mem') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': /sys/block/sda', GptPathRefusal('/sys/block/sda') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': \\.\PhysicalDrive0', GptPathRefusal('\\.\PhysicalDrive0') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': //./PhysicalDrive0', GptPathRefusal('//./PhysicalDrive0') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'', GptPathRefusal('') <> '');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1': '#$D2#$C5#$C7#$A6#$D3#$D4#$D2' /DEV/sda', GptPathRefusal('/DEV/sda') <> '');
  Check(#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF': '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8'', GptPathRefusal(Dir + 'x.img') = '');

  { --- розкладка --- }
  Size := 128 * MiB;
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD'',
    GptDefaultLayout(Size, 64, 'seed-1', Entries, Err));
  Check(#$C4#$D7#$C1' '#$D2#$CF#$DA#$C4#$A6#$CC#$C9'', Length(Entries) = 2);
  Check('ESP '#$DA' 2048', (Entries[0].FirstLba = 2048) and (Entries[0].TypeGuid = GuidEsp));
  Check('ESP 64 '#$ED#$A6#$E2' = 131072 '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7'', Entries[0].LastLba - Entries[0].FirstLba + 1 = 131072);
  Check('/bazar '#$CF#$C4#$D2#$C1#$DA#$D5' '#$D0#$A6#$D3#$CC#$D1' ESP', Entries[1].FirstLba = Entries[0].LastLba + 1);
  TotalSec := Size div 512;
  Check('/bazar '#$C4#$CF' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C7#$CF' '#$CB#$CF#$D2#$C9#$D3#$CE#$CF#$C7#$CF' LBA', Entries[1].LastLba = QWord(TotalSec - 34));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$DA#$C1#$CD#$C1#$CC#$C9#$CA' '#$CF#$C2#$D2#$C1#$DA'', not GptDefaultLayout(32 * MiB, 64, 's', Bad, Err));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$CE#$C5#$CB#$D2#$C1#$D4#$CE#$C9#$CA' 512', not GptDefaultLayout(128 * MiB + 1, 64, 's', Bad, Err));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': ESP '#$DA#$C1#$CD#$C1#$CC#$C9#$CA'', not GptDefaultLayout(Size, 8, 's', Bad, Err));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': ESP '#$DA#$C1#$CA#$CD#$C1#$A4' '#$D7#$C5#$D3#$D8' '#$CF#$C2#$D2#$C1#$DA'', not GptDefaultLayout(Size, 4000, 's', Bad, Err));

  { --- запис ╕ перев╕рка --- }
  Good := Dir + 'good.img';
  Check(#$DA#$C1#$D0#$C9#$D3' '#$CF#$C2#$D2#$C1#$DA#$D5'', GptWriteImage(Good, Size, 'seed-1', Entries, Err));
  Check(#$CF#$C2#$D2#$C1#$DA' '#$CD#$C1#$A4' '#$DA#$C1#$D1#$D7#$CC#$C5#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2'', FileExists(Good) and (ReadAt(Good, Size - 1, 1)[0] = 0));
  F := TFileStream.Create(Good, fmOpenRead or fmShareDenyNone);
  try
    Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$C6#$C1#$CA#$CC#$D5' = '#$D2#$CF#$DA#$CD#$A6#$D2'', F.Size = Size);
  finally
    F.Free;
  end;
  Check('.partial '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF'', not FileExists(Good + '.partial'));
  Check(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$DE#$C9#$D3#$D4#$CF#$C7#$CF' '#$CF#$C2#$D2#$C1#$DA#$D5'', GptVerifyImage(Good, S, Err));
  Check(#$D5' '#$D0#$A6#$C4#$D3#$D5#$CD#$CB#$D5' 2 '#$D2#$CF#$DA#$C4#$A6#$CC#$C9'', Length(S.Entries) = 2);
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$A6#$CD''''#$D1' ESP', S.Entries[0].Name = 'wsm-esp');
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$A6#$CD''''#$D1' bazar', S.Entries[1].Name = 'wsm-bazar');
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$D4#$C9#$D0' bazar', S.Entries[1].TypeGuid = GuidLinuxData);
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': GUID '#$C4#$C9#$D3#$CB#$C1' '#$DA' seed', S.DiskGuid = GptDerivedGuid('seed-1', 'disk'));
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$D3#$C5#$CB#$D4#$CF#$D2#$C9'', S.TotalSectors = QWord(TotalSec));
  Check(#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB': '#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$A6' GUID '#$DA' seed',
    (S.Entries[0].UniqueGuid = GptDerivedGuid('seed-1', 'esp')) and
    (S.Entries[1].UniqueGuid = GptDerivedGuid('seed-1', 'bazar')));

  { --- в╕дтворюван╕сть --- }
  Same := Dir + 'same.img';
  Check(#$DA#$C1#$D0#$C9#$D3' '#$D4#$CF#$C7#$CF' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$D7#$C4#$D2#$D5#$C7#$C5'', GptWriteImage(Same, Size, 'seed-1', Entries, Err));
  Check(#$C7#$CF#$CC#$CF#$D7#$C1' '#$CF#$C2#$D2#$C1#$DA#$D5' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C1'', SameBytes(ReadAt(Good, 0, 34 * 512), ReadAt(Same, 0, 34 * 512)));
  Check(#$C8#$D7#$A6#$D3#$D4' '#$CF#$C2#$D2#$C1#$DA#$D5' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CA'',
    SameBytes(ReadAt(Good, Size - 33 * 512, 33 * 512), ReadAt(Same, Size - 33 * 512, 33 * 512)));
  Check('seed 2: '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'', GptDefaultLayout(Size, 64, 'seed-2', Bad, Err));
  Other := Dir + 'other.img';
  Check('seed 2: '#$DA#$C1#$D0#$C9#$D3'', GptWriteImage(Other, Size, 'seed-2', Bad, Err));
  Check(#$A6#$CE#$DB#$C9#$CA' seed '#$C4#$C1#$A4' '#$A6#$CE#$DB#$C9#$CA' '#$CF#$C2#$D2#$C1#$DA'',
    not SameBytes(ReadAt(Good, 0, 34 * 512), ReadAt(Other, 0, 34 * 512)));

  { --- в╕дмови запису --- }
  Check(#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$A4' '#$A6#$D3#$CE#$D5#$C0#$DE#$C9#$CA'', not GptWriteImage(Good, Size, 'seed-1', Entries, Err));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1': '#$A6#$D3#$CE#$D5#$A4'', Pos(#$A6#$D3#$CE#$D5#$A4'', Err) > 0);
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$C2#$C5#$DA' '#$C6#$C1#$CA#$CC#$A6#$D7'', not GptWriteImage('/dev/null', Size, 's', Entries, Err));
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA': /dev/sdz '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', not FileExists('/dev/sdz') and
    not GptWriteImage('/dev/sdz', Size, 's', Entries, Err));
  Check('.partial '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    (CopyFileTo(Good, Dir + 'p.img.partial')) and
    (not GptWriteImage(Dir + 'p.img', Size, 'seed-1', Entries, Err)) and
    (not FileExists(Dir + 'p.img')));
  Check(#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$CE#$C5' '#$A6#$D3#$CE#$D5#$A4': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    not GptWriteImage(Dir + 'nodir' + PathDelim + 'x.img', Size, 'seed-1', Entries, Err));
  Check(#$DA#$C1#$CD#$C1#$CC#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not GptWriteImage(Dir + 'small.img', 32 * MiB, 's', Entries, Err));
  Check(#$CE#$C5#$CB#$D2#$C1#$D4#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not GptWriteImage(Dir + 'odd.img', Size + 1, 's', Entries, Err));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8'',
    (not FileExists(Dir + 'small.img')) and (not FileExists(Dir + 'odd.img')) and
    (not FileExists(Dir + 'small.img.partial')) and (not FileExists(Dir + 'odd.img.partial')));
{$IFDEF UNIX}
  { Битий символьний зв'язок: запис через нього створив би файл де╕нде. }
  Check(#$C2#$C9#$D4#$C9#$CA' symlink: '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    (fpSymlink(PChar(Dir + 'elsewhere.img'), PChar(Dir + 'dangling.img')) = 0) and
    (not GptWriteImage(Dir + 'dangling.img', Size, 's', Entries, Err)) and
    (not FileExists(Dir + 'elsewhere.img')));
{$ENDIF}

  { --- некоректн╕ записи --- }
  SetLength(Bad, 2);
  Bad[0] := Entries[0];
  Bad[1] := Entries[1];
  Bad[1].FirstLba := Bad[0].LastLba;          { перекриття, ╕ не вир╕вняно }
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].LastLba := QWord(TotalSec);          { поза корисною областю }
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].LastLba := Bad[1].FirstLba - 1;
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CB#$A6#$CE#$C5#$C3#$D8' '#$C4#$CF' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].FirstLba := Bad[1].FirstLba + 1;
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$CF'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].UniqueGuid := Bad[0].UniqueGuid;
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$A6' GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].UniqueGuid := '00000000-0000-0000-0000-000000000000';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].TypeGuid := 'not-a-guid';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$D3#$CD#$A6#$D4#$D4#$D1' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' GUID '#$D4#$C9#$D0#$D5'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].TypeGuid := 'ZZ2A7328-F81F-11D2-BA4B-00A0C93EC93B';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CE#$C5'-hex '#$D5' GUID', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1] := Entries[1];
  Bad[1].Name := '';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$A6#$CD''''#$D1'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := StringOfChar('x', 37);
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$DA#$C1#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := #$CE#$CF#$D4#$C1'';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CE#$C5'-ASCII '#$A6#$CD''''#$D1'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Bad[1].Name := 'a' + #9 + 'b';
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CB#$C5#$D2#$A6#$D7#$CE#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7' '#$A6#$CD#$C5#$CE#$A6'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  SetLength(Bad, 0);
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2'', not GptValidateEntries(QWord(TotalSec), Bad, Err));
  Check(#$DA#$C1#$D0#$C9#$D3#$C9': '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$A6' '#$D0#$D2#$CF#$C8#$CF#$C4#$D1#$D4#$D8'', GptValidateEntries(QWord(TotalSec), Entries, Err));

  { --- кожне пошкодження виявля╓ться --- }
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

  { --- перев╕рка в╕дхиля╓ неповний файл ╕ не-файли --- }
  CopyFileTo(Good, Dir + 'trunc.img');
  F := TFileStream.Create(Dir + 'trunc.img', fmOpenReadWrite or fmShareDenyNone);
  try
    F.Size := Size - 512;
  finally
    F.Free;
  end;
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$CF#$C2#$D2#$C1#$DA' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not GptVerifyImage(Dir + 'trunc.img', S, Err));
  F := TFileStream.Create(Dir + 'odd2.img', fmCreate);
  try
    F.Size := Size + 100;
  finally
    F.Free;
  end;
  Check(#$CE#$C5#$CB#$D2#$C1#$D4#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not GptVerifyImage(Dir + 'odd2.img', S, Err));
  F := TFileStream.Create(Dir + 'zero.img', fmCreate);
  try
    F.Size := Size;
  finally
    F.Free;
  end;
  Check(#$CF#$C2#$D2#$C1#$DA' '#$DA' '#$CE#$D5#$CC#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not GptVerifyImage(Dir + 'zero.img', S, Err));
  Check(#$C4#$C9#$D2#$C5#$CB#$D4#$CF#$D2#$A6#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', not GptVerifyImage(Dir, S, Err));
  Check('verify '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0'', not GptVerifyImage('/dev/null', S, Err));
  Check('verify: '#$C6#$C1#$CA#$CC#$C1' '#$CE#$C5#$CD#$C1'', not GptVerifyImage(Dir + 'nope.img', S, Err));

  { --- перев╕рка ловить некоректн╕ таблиц╕ з правильними CRC --- }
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
  Check(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1' '#$DA' '#$DE#$C9#$CE#$CE#$C9#$CD#$C9' CRC '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not GptVerifyImage(Dir + 'overlap.img', S, Err));
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1': '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1'', Pos(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1'', Err) > 0);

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
  Check(#$CD#$C5#$D6#$A6' '#$D0#$CF#$DA#$C1' '#$C4#$C9#$D3#$CB#$CF#$CD' '#$DA' '#$DE#$C9#$CE#$CE#$C9#$CD#$C9' CRC '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not GptVerifyImage(Dir + 'beyond.img', S, Err));

  { --- р╕зн╕ розм╕ри образу --- }
  Sizes[0] := 64 * MiB;
  Sizes[1] := 200 * MiB + 512 * 7;
  Sizes[2] := 1024 * MiB;
  for I := 0 to High(Sizes) do
  begin
    Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' ' + IntToStr(I), GptDefaultLayout(Sizes[I], 16, 'sz', Entries, Err));
    Check(#$DA#$C1#$D0#$C9#$D3' ' + IntToStr(I), GptWriteImage(Dir + 'sz' + IntToStr(I) + '.img',
      Sizes[I], 'sz', Entries, Err));
    Check(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' ' + IntToStr(I), GptVerifyImage(Dir + 'sz' + IntToStr(I) + '.img', S, Err));
    Check(#$CB#$D2#$C1#$CA' '#$CB#$CF#$D2#$C9#$D3#$CE#$CF#$A7' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' ' + IntToStr(I),
      S.Entries[1].LastLba = S.LastUsable);
  end;

  { прибирання: тека створена цим процесом }
  for I := 0 to 2 do
    DeleteFile(Dir + 'sz' + IntToStr(I) + '.img');
  DeleteFile(Good); DeleteFile(Same); DeleteFile(Other);
  DeleteFile(Dir + 'p.img.partial'); DeleteFile(Dir + 'trunc.img');
  DeleteFile(Dir + 'odd2.img'); DeleteFile(Dir + 'zero.img');
  DeleteFile(Dir + 'overlap.img'); DeleteFile(Dir + 'beyond.img');
  DeleteFile(Dir + 'dangling.img');
  RemoveDir(Dir);

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Total, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('WSM_GPT_IMAGE_SELFTEST_OK');
end.
