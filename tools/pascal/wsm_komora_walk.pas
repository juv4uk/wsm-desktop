{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ wsm_komora_walk: обхід тому "Комори" через читач для тестів і хостового інструмента: перелік пакетів і вмісту у текстовому вигляді, що збігається з еталоном збирача (KbListing). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit wsm_komora_walk;

interface

uses
  SysUtils, wsm_sha256, wsm_komora_types, wsm_komora_read, wsm_komora_build;

var
  WalkErr: LongInt;

function WalkIndex(var V: TKmVolume): RawByteString;
function ReadAllHash(var V: TKmVolume; const X: TKmExtent; var H: TKmHash): LongInt;

implementation

type
  TEntArr = array of TKmDirEntry;
  TKeyRec = record
    Key: TKmHash;
    Ptr: TKmBlockPtr;
  end;
  TKeyArr = array of TKeyRec;

var
  GEnts: TEntArr;
  GKeys: TKeyArr;

function CollectEntry(Ctx: Pointer; const E: TKmDirEntry): Boolean;
begin
  SetLength(GEnts, Length(GEnts) + 1);
  GEnts[High(GEnts)] := E;
  CollectEntry := True;
end;

function CollectKey(Ctx: Pointer; const Key: TKmHash; const P: TKmBlockPtr): Boolean;
begin
  SetLength(GKeys, Length(GKeys) + 1);
  GKeys[High(GKeys)].Key := Key;
  GKeys[High(GKeys)].Ptr := P;
  CollectKey := True;
end;

function EntName(const E: TKmDirEntry): RawByteString;
var
  I: LongInt;
begin
  SetLength(EntName, E.NameLen);
  for I := 0 to E.NameLen - 1 do
    PByte(@EntName[I + 1])^ := E.Name[I];
end;

function HexOf(const H: TSha256Digest): string;
begin
  HexOf := KbHex(H);
end;

function ReadAllHash(var V: TKmVolume; const X: TKmExtent; var H: TKmHash): LongInt;
var
  C: TSha256Ctx;
  Buf: array[0..4999] of Byte;
  Pos, Got: QWord;
  Rc: LongInt;
begin
  Sha256Init(C);
  Pos := 0;
  while Pos < X.Size do
  begin
    Rc := KmExtentRead(V, X, Pos, SizeOf(Buf), @Buf[0], Got);
    if Rc <> KmOk then
      Exit(Rc);
    if Got = 0 then
      Exit(KmErrCorrupt);
    Sha256Update(C, @Buf[0], Got);
    Pos := Pos + Got;
  end;
  Sha256Final(C, H);
  ReadAllHash := KmOk;
end;

function WalkDir(var V: TKmVolume; const Dir: TKmBlockPtr; const Prefix: RawByteString): RawByteString;
var
  Ents: TEntArr;
  I: LongInt;
  Rc: LongInt;
  X: TKmExtent;
  H: TKmHash;
  Kind: RawByteString;
  Nm, ChildPrefix: RawByteString;
begin
  SetLength(WalkDir, 0);
  SetLength(GEnts, 0);
  Rc := KmDirEach(V, Dir, @CollectEntry, nil);
  if Rc <> KmOk then
  begin
    WalkErr := Rc;
    Exit;
  end;
  Ents := GEnts;
  GEnts := nil;
  for I := 0 to High(Ents) do
  begin
    Nm := Prefix;
    AppendBytes(Nm, EntName(Ents[I]));
    case Ents[I].Kind of
      KmKindDir:
        begin
          AppendBytes(WalkDir, Nm);
          AppendBytes(WalkDir, ' dir 0 0 -'#10);
          ChildPrefix := Nm;
          AppendBytes(ChildPrefix, '/');
          AppendBytes(WalkDir, WalkDir(V, Ents[I].Child, ChildPrefix));
          if WalkErr <> KmOk then Exit;
        end;
      KmKindFile, KmKindSymlink:
        begin
          Rc := KmOpenFile(V, Ents[I].Child, Ents[I].Mode, X);
          if Rc = KmOk then
            Rc := ReadAllHash(V, X, H);
          if Rc <> KmOk then
          begin
            WalkErr := Rc;
            Exit;
          end;
          if Ents[I].Kind = KmKindFile then Kind := 'file' else Kind := 'link';
          AppendBytes(WalkDir, Nm);
          AppendBytes(WalkDir, ' ');
          AppendBytes(WalkDir, Kind);
          AppendBytes(WalkDir, ' ');
          AppendBytes(WalkDir, IntToStr(Ents[I].Mode));
          AppendBytes(WalkDir, ' ');
          AppendBytes(WalkDir, IntToStr(X.Size));
          AppendBytes(WalkDir, ' ');
          AppendBytes(WalkDir, KbHex(H));
          AppendBytes(WalkDir, #10);
        end;
    else
      begin
        WalkErr := KmErrCorrupt;
        Exit;
      end;
    end;
  end;
end;

{ Усі пакети поточного індексу: "pkg <ключ>" і вміст. }
function WalkIndex(var V: TKmVolume): RawByteString;
var
  Keys: TKeyArr;
  I: LongInt;
  Rc: LongInt;
begin
  SetLength(WalkIndex, 0);
  SetLength(GKeys, 0);
  Rc := KmIndexEach(V, @CollectKey, nil);
  if Rc <> KmOk then
  begin
    WalkErr := Rc;
    Exit;
  end;
  Keys := GKeys;
  GKeys := nil;
  for I := 0 to High(Keys) do
  begin
    AppendBytes(WalkIndex, 'pkg ');
    AppendBytes(WalkIndex, KbHex(Keys[I].Key));
    AppendBytes(WalkIndex, #10);
    AppendBytes(WalkIndex, WalkDir(V, Keys[I].Ptr, ''));
    if WalkErr <> KmOk then Exit;
  end;
end;


end.
