{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ wsm_komora_walk: обх╕д тому "Комори" через читач для тест╕в ╕ хостового ╕нструмента: перел╕к пакет╕в ╕ вм╕сту у текстовому вигляд╕, що зб╕га╓ться з еталоном збирача (KbListing). }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
unit wsm_komora_walk;

interface

uses
  SysUtils, wsm_sha256, wsm_komora_types, wsm_komora_read, wsm_komora_build;

var
  WalkErr: Integer;

function WalkIndex(var V: TKmVolume): RawByteString;
function ReadAllHash(var V: TKmVolume; const X: TKmExtent; out H: TKmHash): Integer;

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
  Result := True;
end;

function CollectKey(Ctx: Pointer; const Key: TKmHash; const P: TKmBlockPtr): Boolean;
begin
  SetLength(GKeys, Length(GKeys) + 1);
  GKeys[High(GKeys)].Key := Key;
  GKeys[High(GKeys)].Ptr := P;
  Result := True;
end;

function EntName(const E: TKmDirEntry): RawByteString;
var
  I: Integer;
begin
  SetLength(Result, E.NameLen);
  for I := 0 to E.NameLen - 1 do
    PByte(@Result[I + 1])^ := E.Name[I];
end;

function HexOf(const H: TSha256Digest): string;
begin
  Result := KbHex(H);
end;

function ReadAllHash(var V: TKmVolume; const X: TKmExtent; out H: TKmHash): Integer;
var
  C: TSha256Ctx;
  Buf: array[0..4999] of Byte;
  Pos, Got: QWord;
  Rc: Integer;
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
  Result := KmOk;
end;

function WalkDir(var V: TKmVolume; const Dir: TKmBlockPtr; const Prefix: RawByteString): RawByteString;
var
  Ents: TEntArr;
  I: Integer;
  Rc: Integer;
  X: TKmExtent;
  H: TKmHash;
  Kind: RawByteString;
  Nm, ChildPrefix: RawByteString;
begin
  SetLength(Result, 0);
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
          AppendBytes(Result, Nm);
          AppendBytes(Result, ' dir 0 0 -'#10);
          ChildPrefix := Nm;
          AppendBytes(ChildPrefix, '/');
          AppendBytes(Result, WalkDir(V, Ents[I].Child, ChildPrefix));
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
          AppendBytes(Result, Nm);
          AppendBytes(Result, ' ');
          AppendBytes(Result, Kind);
          AppendBytes(Result, ' ');
          AppendBytes(Result, IntToStr(Ents[I].Mode));
          AppendBytes(Result, ' ');
          AppendBytes(Result, IntToStr(X.Size));
          AppendBytes(Result, ' ');
          AppendBytes(Result, KbHex(H));
          AppendBytes(Result, #10);
        end;
    else
      begin
        WalkErr := KmErrCorrupt;
        Exit;
      end;
    end;
  end;
end;

{ Ус╕ пакети поточного ╕ндексу: "pkg <ключ>" ╕ вм╕ст. }
function WalkIndex(var V: TKmVolume): RawByteString;
var
  Keys: TKeyArr;
  I: Integer;
  Rc: Integer;
begin
  SetLength(Result, 0);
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
    AppendBytes(Result, 'pkg ');
    AppendBytes(Result, KbHex(Keys[I].Key));
    AppendBytes(Result, #10);
    AppendBytes(Result, WalkDir(V, Keys[I].Ptr, ''));
    if WalkErr <> KmOk then Exit;
  end;
end;


end.
