{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm_komora_tool: інженерний інструмент для CI й тестів "Комори" (ADR 0044, P1).
  Не є програмою користувача (кожна програма системи це вікно, ADR 0015); пише лише
  у файл-образ, фізичних пристроїв не торкається.

    wsm-komora make FILE       зібрати тестовий образ із трьох поколінь; на stdout
                               еталонний перелік поточного покоління
    wsm-komora list FILE       обійти поточний індекс читачем, надрукувати перелік
    wsm-komora rings FILE      перелік кілець (покоління й імена)
    wsm-komora populate-cache IMAGE SEED КЕШ РІВЕНЬ [ID...]
                               пакети з кешу bazar/ (system.manifest або ці ID) перевірити, розгорнути
                               у тимчасове сховище й записати в розділ /bazar GPT-образу; РІВЕНЬ 1..4
    wsm-komora populate IMAGE SEED КЛЮЧ:ТЕКА...
                               записати "Комору" в єдиний розділ Linux data GPT-образу
                               (створеного wsm-gpt-image) з тек пакетів і прочитати назад;
                               КЛЮЧ це 64 hex-літери. Друкує komora.base, komora.blocks.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program wsm_komora_tool;

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, wsm_sha256, wsm_komora_types, wsm_komora_read, wsm_komora_build,
  wsm_komora_walk, wsm_komora_fixture, wsm_komora_write, wsm_komora_image,
  wsm_komora_cache;

const
  ImageBlocks = 256;

var
  GFile: TFileStream;

procedure WriteRaw(const Data: RawByteString);
var
  Written, Count: LongInt;
begin
  if Length(Data) = 0 then
    Exit;
  Flush(Output);
  Written := 0;
  while Written < Length(Data) do
  begin
    Count := FileWrite(TextRec(Output).Handle, Data[Written + 1],
      Length(Data) - Written);
    if Count <= 0 then
      Halt(1);
    Inc(Written, Count);
  end;
end;

function FileRead(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
begin
  FileRead := False;
  GFile.Position := Block * KmBlockSize;
  FileRead := GFile.Read(Buf^, KmBlockSize) = KmBlockSize;
end;

function PathRefused(const P: string): Boolean;
begin
  PathRefused := (Pos('/dev/', P) = 1) or (Pos('/proc/', P) = 1) or (Pos('/sys/', P) = 1) or
    (Pos('\\.\', P) = 1) or (Pos('//./', P) = 1) or (P = '');
end;

function CmdMake(const Path: string): LongInt;
var
  B: TKomoraBuilder;
  F: TFileStream;
  I: LongInt;
  Keys: array of TKmHash;
  Trees: array of TKbNode;
  Order: array of LongInt;
  J, K: LongInt;
begin
  if PathRefused(Path) then
  begin
    WriteLn(StdErr, 'komora: відмова: шлях не є файлом-образом');
    CmdMake := 2; Exit;
  end;
  if FileExists(Path) then
  begin
    WriteLn(StdErr, 'komora: відмова: файл уже існує');
    CmdMake := 2; Exit;
  end;
  B := TKomoraBuilder.Create(ImageBlocks);
  B.IndexFanout := 3;
  SetLength(Keys, 8);
  SetLength(Trees, 8);
  Keys[0] := KbKey(1); Trees[0] := BuildFirstTree;
  B.AddPackage(Keys[0], Trees[0]);
  B.Commit('first');
  for I := 2 to 3 do
  begin
    Keys[I - 1] := KbKey(I); Trees[I - 1] := BuildSmallTree(I);
    B.AddPackage(Keys[I - 1], Trees[I - 1]);
  end;
  B.Commit('second');
  for I := 4 to 8 do
  begin
    Keys[I - 1] := KbKey(I); Trees[I - 1] := BuildSmallTree(I);
    B.AddPackage(Keys[I - 1], Trees[I - 1]);
  end;
  B.Commit('third');
  F := TFileStream.Create(Path, fmCreate);
  F.WriteBuffer(B.Image[0], Length(B.Image));
  F.Free;
  { еталон: пакети за зростанням ключа }
  SetLength(Order, 8);
  for I := 0 to 7 do Order[I] := I;
  for I := 1 to 7 do
  begin
    K := Order[I];
    J := I - 1;
    while (J >= 0) and (CompareByte(Keys[K][0], Keys[Order[J]][0], 32) < 0) do
    begin
      Order[J + 1] := Order[J];
      Dec(J);
    end;
    Order[J + 1] := K;
  end;
  for I := 0 to 7 do
  begin
    WriteLn('pkg ', KbHex(Keys[Order[I]]));
    WriteRaw(KbListing(Trees[Order[I]], ''));
  end;
  WriteLn('komora.generation=', B.Generation);
  WriteLn('komora.blocks=', B.Total);
  CmdMake := 0;
end;

function CmdOpen(const Path: string; var V: TKmVolume): LongInt;
var
  Rc: LongInt;
begin
  if PathRefused(Path) or (not FileExists(Path)) then
  begin
    WriteLn(StdErr, 'komora: нема файла-образу');
    CmdOpen := 2; Exit;
  end;
  GFile := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Rc := KmOpen(V, @FileRead, nil, GFile.Size div KmBlockSize);
  if Rc <> KmOk then
  begin
    WriteLn(StdErr, 'komora: не відкрито: ', KmErrorName(Rc));
    CmdOpen := 1; Exit;
  end;
  CmdOpen := 0;
end;

function CmdList(const Path: string): LongInt;
var
  V: TKmVolume;
  Text: RawByteString;
begin
  CmdList := CmdOpen(Path, V);
  if CmdList <> 0 then Exit;
  WalkErr := KmOk;
  Text := WalkIndex(V);
  if WalkErr <> KmOk then
  begin
    WriteLn(StdErr, 'komora: помилка читання: ', KmErrorName(WalkErr));
    CmdList := 1; Exit;
  end;
  WriteRaw(Text);
  WriteLn('komora.generation=', V.Slot.Generation);
  WriteLn('komora.blocks=', V.DeviceBlocks);
end;

function CmdRings(const Path: string): LongInt;
var
  V: TKmVolume;
  Cnt, I: QWord;
  R: TKmRingRecord;
  Rc: LongInt;
begin
  CmdRings := CmdOpen(Path, V);
  if CmdRings <> 0 then Exit;
  Rc := KmRingCount(V, Cnt);
  if Rc <> KmOk then
  begin
    WriteLn(StdErr, 'komora: кільця: ', KmErrorName(Rc));
    CmdRings := 1; Exit;
  end;
  for I := 0 to Cnt - 1 do
  begin
    Rc := KmRingGet(V, I, R);
    if Rc <> KmOk then
    begin
      WriteLn(StdErr, 'komora: кільце: ', KmErrorName(Rc));
      CmdRings := 1; Exit;
    end;
    WriteLn('ring ', R.Generation, ' ', PChar(@R.Name[0]));
  end;
end;

function CmdPopulate: LongInt;
var
  Pkgs: TKwPackages;
  I, P: LongInt;
  Arg, Err: string;
  Place: TKomoraPlace;
begin
  if ParamCount < 3 then
  begin
    WriteLn(StdErr, 'використання: wsm-komora populate ОБРАЗ SEED КЛЮЧ:ТЕКА...');
    CmdPopulate := 2; Exit;
  end;
  SetLength(Pkgs, 0);
  for I := 4 to ParamCount do
  begin
    Arg := ParamStr(I);
    P := Pos(':', Arg);
    SetLength(Pkgs, Length(Pkgs) + 1);
    if (P <> 65) or (not KomoraKeyFromHex(Copy(Arg, 1, 64), Pkgs[High(Pkgs)].Key)) then
    begin
      WriteLn(StdErr, 'komora: очікується КЛЮЧ(64 hex):ТЕКА, отримано: ', Arg);
      CmdPopulate := 2; Exit;
    end;
    Pkgs[High(Pkgs)].Dir := Copy(Arg, 66, Length(Arg));
  end;
  if not KomoraPopulate(ParamStr(2), ParamStr(3), Pkgs, Place, Err) then
  begin
    WriteLn(StdErr, 'komora: ', Err);
    CmdPopulate := 1; Exit;
  end;
  WriteLn('komora.base=', Place.Base);
  WriteLn('komora.blocks=', Place.Blocks);
  WriteLn('komora.generation=', Place.Generation);
  WriteLn('komora.packages=', Length(Pkgs));
  CmdPopulate := 0;
end;

{ Порожній стан системи: пакет wsm.state з файлом boots=0; розмір тому в МіБ
  (типово 4). «Комора» поки не звільняє місця, тому для щоденного столу беруть більше. }
function CmdMakeState(const Path: string): LongInt;
var
  S: TFileStream;
  Pkgs: TKwPackages;
  Name, Dir, Err: string;
  F: TFileStream;
  Zero: AnsiChar;
  Blocks: LongInt;
begin
  Blocks := 1024;
  if ParamCount >= 3 then
  begin
    if (not TryStrToInt(ParamStr(3), Blocks)) or (Blocks < 4) or (Blocks > 1024) then
    begin
      WriteLn(StdErr, 'використання: wsm-komora make-state ОБРАЗ [МіБ 4..1024]');
      CmdMakeState := 2; Exit;
    end;
    Blocks := Blocks * (1048576 div KmBlockSize);
  end;
  Name := 'wsm.state';
  SetLength(Pkgs, 1);
  Sha256Buf(@Name[1], Length(Name), Pkgs[0].Key);
  Dir := Path + '.state';
  ForceDirectories(Dir);
  F := TFileStream.Create(Dir + '/boots', fmCreate);
  Zero := '0';
  F.WriteBuffer(Zero, 1);
  F.Free;
  Pkgs[0].Dir := Dir;
  S := TFileStream.Create(Path, fmCreate);
  S.Size := Int64(Blocks) * KmBlockSize;
  if not KomoraFormat(S, 0, Blocks, 'state', Pkgs, Err) then
  begin
    WriteLn(StdErr, 'komora: ', Err);
    S.Free;
    DeleteFile(Dir + '/boots');
    RemoveDir(Dir);
    CmdMakeState := 1; Exit;
  end;
  S.Free;
  DeleteFile(Dir + '/boots');
  RemoveDir(Dir);
  CmdMakeState := 0;
end;

function CmdPopulateCache: LongInt;
var
  Ids, Names: TCacheIds;
  Level, I: LongInt;
  Place: TKomoraPlace;
  Err: string;
begin
  if (ParamCount < 5) or (not TryStrToInt(ParamStr(5), Level)) or (Level < 1) or (Level > 4) then
  begin
    WriteLn(StdErr, 'використання: wsm-komora populate-cache ОБРАЗ SEED КЕШ РІВЕНЬ(1..4) [ID...]');
    CmdPopulateCache := 2; Exit;
  end;
  SetLength(Ids, 0);
  for I := 6 to ParamCount do
  begin
    SetLength(Ids, Length(Ids) + 1);
    Ids[High(Ids)] := ParamStr(I);
  end;
  if not KomoraPopulateFromCache(ParamStr(2), ParamStr(3), ParamStr(4), Level, Ids, Place, Names, Err) then
  begin
    WriteLn(StdErr, 'komora: ', Err);
    CmdPopulateCache := 1; Exit;
  end;
  for I := 0 to High(Names) do
    WriteLn('komora.package=', Names[I]);
  WriteLn('komora.base=', Place.Base);
  WriteLn('komora.blocks=', Place.Blocks);
  WriteLn('komora.generation=', Place.Generation);
  WriteLn('komora.packages=', Length(Names));
  CmdPopulateCache := 0;
end;

begin
  if ParamCount < 2 then
  begin
    WriteLn(StdErr, 'використання: wsm-komora make|list|rings|populate|populate-cache ...');
    Halt(2);
  end;
  if ParamStr(1) = 'make' then Halt(CmdMake(ParamStr(2)))
  else if ParamStr(1) = 'make-state' then Halt(CmdMakeState(ParamStr(2)))
  else if ParamStr(1) = 'list' then Halt(CmdList(ParamStr(2)))
  else if ParamStr(1) = 'rings' then Halt(CmdRings(ParamStr(2)))
  else if ParamStr(1) = 'populate' then Halt(CmdPopulate)
  else if ParamStr(1) = 'populate-cache' then Halt(CmdPopulateCache)
  else
  begin
    WriteLn(StdErr, 'невідома команда');
    Halt(2);
  end;
end.
