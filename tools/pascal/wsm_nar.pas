{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  wsm-nar: детермінований архів папки (формат NAR), чистий FPC.

    wsm-nar pack   ПАПКА ФАЙЛ.nar    запакувати папку
    wsm-nar unpack ФАЙЛ.nar ПАПКА    розпакувати в нову (неіснуючу) папку
    wsm-nar test                     самоперевірка у тимчасовій папці

  Програма це папка, у дорозі це архів тієї самої папки (ADR 0029). Архів не містить
  часових міток, власників і прав, окрім одного біта «виконуваний»: та сама папка
  завжди дає ті самі байти, тож хеш архіву однозначно називає вміст.

  Формат: рядки з 8-байтовою довжиною (little-endian) і доповненням нулями до кратності 8.
  Це той самий NAR, що читає й пише guix, тож архіви з нашого кешу розпаковуються тут.

  Розпакування недовірливе: імена з «/», «.», «..» і порожні відхиляються, наявна папка
  призначення не перезаписується.
}
{$mode objfpc}{$H+}
program wsm_nar;

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF};

const
  Magic = 'nix-archive-1';
  MaxToken = 1 shl 20;          { службові рядки (імена, цілі посилань) не більші за 1 МіБ }

type
  ENar = class(Exception);

{ ---------- запис ---------- }

procedure PutU64(S: TStream; V: QWord);
var
  B: array[0..7] of Byte;
  I: Integer;
begin
  for I := 0 to 7 do
  begin
    B[I] := V and $FF;
    V := V shr 8;
  end;
  S.WriteBuffer(B, 8);
end;

procedure PutPad(S: TStream; Len: QWord);
var
  Z: array[0..7] of Byte;
  N: Integer;
begin
  N := Integer((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    FillChar(Z, SizeOf(Z), 0);
    S.WriteBuffer(Z, N);
  end;
end;

procedure PutStr(S: TStream; const T: string);
begin
  PutU64(S, Length(T));
  if Length(T) > 0 then
    S.WriteBuffer(T[1], Length(T));
  PutPad(S, Length(T));
end;

function IsLink(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpLStat(Path, St) = 0) and fpS_ISLNK(St.st_mode);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function IsExec(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpStat(Path, St) = 0) and ((St.st_mode and S_IXUSR) <> 0);
end;
{$ELSE}
begin
  Result := False;
end;
{$ENDIF}

function LinkTarget(const Path: string): string;
begin
{$IFDEF UNIX}
  Result := fpReadLink(Path);
{$ELSE}
  Result := '';
{$ENDIF}
end;

function ByteLess(const A, B: string): Integer;
begin
  Result := CompareStr(A, B);   { побайтове порівняння: порядок однаковий на всіх системах }
end;

procedure SortNames(L: TStringList);
var
  I, J: Integer;
  T: string;
begin
  for I := 1 to L.Count - 1 do
  begin
    T := L[I];
    J := I - 1;
    while (J >= 0) and (ByteLess(L[J], T) > 0) do
    begin
      L[J + 1] := L[J];
      Dec(J);
    end;
    L[J + 1] := T;
  end;
end;

procedure PackNode(S: TStream; const Path: string);
var
  F: TFileStream;
  Names: TStringList;
  SR: TSearchRec;
  I: Integer;
  Size: Int64;
begin
  PutStr(S, '(');
  PutStr(S, 'type');
  if IsLink(Path) then
  begin
    PutStr(S, 'symlink');
    PutStr(S, 'target');
    PutStr(S, LinkTarget(Path));
  end
  else if DirectoryExists(Path) then
  begin
    PutStr(S, 'directory');
    Names := TStringList.Create;
    try
      if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, SR) = 0 then
      begin
        repeat
          if (SR.Name <> '.') and (SR.Name <> '..') then
            Names.Add(SR.Name);
        until FindNext(SR) <> 0;
        FindClose(SR);
      end;
      SortNames(Names);
      for I := 0 to Names.Count - 1 do
      begin
        PutStr(S, 'entry');
        PutStr(S, '(');
        PutStr(S, 'name');
        PutStr(S, Names[I]);
        PutStr(S, 'node');
        PackNode(S, IncludeTrailingPathDelimiter(Path) + Names[I]);
        PutStr(S, ')');
      end;
    finally
      Names.Free;
    end;
  end
  else
  begin
    PutStr(S, 'regular');
    if IsExec(Path) then
    begin
      PutStr(S, 'executable');
      PutStr(S, '');
    end;
    PutStr(S, 'contents');
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      Size := F.Size;
      PutU64(S, QWord(Size));
      if Size > 0 then
        S.CopyFrom(F, Size);
      PutPad(S, QWord(Size));
    finally
      F.Free;
    end;
  end;
  PutStr(S, ')');
end;

procedure NarPack(const Dir: string; S: TStream);
begin
  if not (DirectoryExists(Dir) or FileExists(Dir)) then
    raise ENar.Create('немає що пакувати: ' + Dir);
  PutStr(S, Magic);
  PackNode(S, ExcludeTrailingPathDelimiter(Dir));
end;

{ ---------- читання ---------- }

function GetU64(S: TStream): QWord;
var
  B: array[0..7] of Byte;
  I: Integer;
begin
  if S.Read(B, 8) <> 8 then
    raise ENar.Create('архів обірвано');
  Result := 0;
  for I := 7 downto 0 do
    Result := (Result shl 8) or B[I];
end;

procedure SkipPad(S: TStream; Len: QWord);
var
  Z: array[0..7] of Byte;
  N, I: Integer;
begin
  N := Integer((8 - (Len and 7)) and 7);
  if N > 0 then
  begin
    if S.Read(Z, N) <> N then
      raise ENar.Create('архів обірвано');
    for I := 0 to N - 1 do
      if Z[I] <> 0 then
        raise ENar.Create('доповнення не з нулів');
  end;
end;

function GetStr(S: TStream): string;
var
  L: QWord;
begin
  L := GetU64(S);
  if L > MaxToken then
    raise ENar.Create('рядок завеликий');
  SetLength(Result, Integer(L));
  if L > 0 then
    if S.Read(Result[1], Integer(L)) <> Integer(L) then
      raise ENar.Create('архів обірвано');
  SkipPad(S, L);
end;

procedure Expect(S: TStream; const Want: string);
var
  Got: string;
begin
  Got := GetStr(S);
  if Got <> Want then
    raise ENar.Create('очікувалось «' + Want + '», знайдено «' + Got + '»');
end;

procedure CheckName(const N: string);
begin
  if (N = '') or (N = '.') or (N = '..') or (Pos('/', N) > 0) or (Pos('\', N) > 0) or (Pos(#0, N) > 0) then
    raise ENar.Create('недопустиме ім''я в архіві: «' + N + '»');
end;

procedure UnpackNode(S: TStream; const Path: string);
var
  Typ, Tok, Name, Prev, Target: string;
  Len, Left: QWord;
  Exec: Boolean;
  F: TFileStream;
  Buf: array[0..65535] of Byte;
  N: Integer;
begin
  Expect(S, '(');
  Expect(S, 'type');
  Typ := GetStr(S);
  if Typ = 'directory' then
  begin
    if not CreateDir(Path) then
      raise ENar.Create('не вдалось створити папку ' + Path);
    Prev := '';
    while True do
    begin
      Tok := GetStr(S);
      if Tok = ')' then
        Exit;
      if Tok <> 'entry' then
        raise ENar.Create('очікувалось entry або «)», знайдено «' + Tok + '»');
      Expect(S, '(');
      Expect(S, 'name');
      Name := GetStr(S);
      CheckName(Name);
      if (Prev <> '') and (ByteLess(Prev, Name) >= 0) then
        raise ENar.Create('імена в папці не за порядком: «' + Name + '»');
      Prev := Name;
      Expect(S, 'node');
      UnpackNode(S, IncludeTrailingPathDelimiter(Path) + Name);
      Expect(S, ')');
    end;
  end
  else if Typ = 'regular' then
  begin
    Exec := False;
    Tok := GetStr(S);
    if Tok = 'executable' then
    begin
      Expect(S, '');
      Exec := True;
      Tok := GetStr(S);
    end;
    if Tok <> 'contents' then
      raise ENar.Create('очікувалось contents, знайдено «' + Tok + '»');
    Len := GetU64(S);
    F := TFileStream.Create(Path, fmCreate);
    try
      Left := Len;
      while Left > 0 do
      begin
        if Left > SizeOf(Buf) then N := SizeOf(Buf) else N := Integer(Left);
        if S.Read(Buf, N) <> N then
          raise ENar.Create('архів обірвано');
        F.WriteBuffer(Buf, N);
        Dec(Left, N);
      end;
    finally
      F.Free;
    end;
    SkipPad(S, Len);
{$IFDEF UNIX}
    if Exec then
      fpChmod(Path, &755)
    else
      fpChmod(Path, &644);
{$ELSE}
    if Exec then;
{$ENDIF}
    Expect(S, ')');
  end
  else if Typ = 'symlink' then
  begin
    Expect(S, 'target');
    Target := GetStr(S);
{$IFDEF UNIX}
    if fpSymlink(PChar(Target), PChar(Path)) <> 0 then
      raise ENar.Create('не вдалось створити посилання ' + Path);
{$ELSE}
    raise ENar.Create('символьні посилання тут не підтримуються: ' + Path);
{$ENDIF}
    Expect(S, ')');
  end
  else
    raise ENar.Create('невідомий тип вузла «' + Typ + '»');
end;

procedure NarUnpack(S: TStream; const Dir: string);
begin
  if DirectoryExists(Dir) or FileExists(Dir) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + Dir);
  Expect(S, Magic);
  UnpackNode(S, ExcludeTrailingPathDelimiter(Dir));
  if S.Position <> S.Size then
    raise ENar.Create('після архіву є зайві дані');
end;

{ ---------- самоперевірка ---------- }

var
  Failed: Integer = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ок    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

procedure WriteFile(const Path, Text: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Text) > 0 then
      F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
end;

procedure RemoveTree(const Dir: string);
var
  SR: TSearchRec;
  P: string;
begin
  if IsLink(Dir) then
  begin
    DeleteFile(Dir);
    Exit;
  end;
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        P := IncludeTrailingPathDelimiter(Dir) + SR.Name;
        if IsLink(P) then
          DeleteFile(P)
        else if (SR.Attr and faDirectory) <> 0 then
          RemoveTree(P)
        else
          DeleteFile(P);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  RemoveDir(Dir);
end;

function SizeOfFile(const Path: string): Int64;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Result := F.Size;
  finally
    F.Free;
  end;
end;

function PackToString(const Dir: string): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    NarPack(Dir, M);
    SetLength(Result, M.Size);
    if M.Size > 0 then
      Move(M.Memory^, Result[1], M.Size);
  finally
    M.Free;
  end;
end;

function Unpacks(const Data, Dir: string): Boolean;
var
  M: TMemoryStream;
begin
  Result := True;
  M := TMemoryStream.Create;
  try
    if Length(Data) > 0 then
      M.WriteBuffer(Data[1], Length(Data));
    M.Position := 0;
    try
      NarUnpack(M, Dir);
    except
      on ENar do
        Result := False;
    end;
  finally
    M.Free;
  end;
end;

function Str8(const T: string): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    PutStr(M, T);
    SetLength(Result, M.Size);
    Move(M.Memory^, Result[1], M.Size);
  finally
    M.Free;
  end;
end;

procedure SelfTest;
var
  Root, A, B, Hi, Evil: string;
  X, Y, Z: string;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'wsm-nar-test-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  ForceDirectories(Root + PathDelim + 'a' + PathDelim + 'sub');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'b.txt', 'привіт' + #10);
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'empty', '');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', 'zz');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'A-first', '1234567');   { 7 байтів: перевірка доповнення }
{$IFDEF UNIX}
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'run.sh', '#!/bin/sh' + #10);
  fpChmod(Root + PathDelim + 'a' + PathDelim + 'run.sh', &755);
  fpSymlink('b.txt', PChar(Root + '/a/link'));
{$ENDIF}
  try
    { формат на найменшому прикладі: один файл «hi» }
    WriteFile(Root + PathDelim + 'hi', 'hi');
    Hi := PackToString(Root + PathDelim + 'hi');
    Check('один файл: рівно 120 байтів і правильна шапка',
          (Length(Hi) = 120) and (Copy(Hi, 1, 24) = Str8(Magic)) and
          (Copy(Hi, 25, 16) = Str8('(')) and (Copy(Hi, 57, 16) = Str8('regular')) and
          (Copy(Hi, 89, 16) = Str8('hi')) and (Copy(Hi, 105, 16) = Str8(')')));

    { детермінованість: інші часові мітки не міняють жодного байта }
    X := PackToString(Root + PathDelim + 'a');
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'b.txt', DateTimeToFileDate(EncodeDate(2001, 2, 3)));
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', DateTimeToFileDate(EncodeDate(1999, 9, 9)));
    Y := PackToString(Root + PathDelim + 'a');
    Check('часові мітки не впливають на архів', X = Y);

    { круговий шлях: пакуємо, розпаковуємо, пакуємо знову, байти однакові }
    A := Root + PathDelim + 'out1';
    Check('розпакування справжнього архіву вдалось', Unpacks(X, A));
    Z := PackToString(A);
    Check('запакувати розпаковане дає ті самі байти', X = Z);
    Check('вміст файла збережено',
          FileExists(A + PathDelim + 'b.txt') and (SizeOfFile(A + PathDelim + 'b.txt') = Length('привіт' + #10)));
    Check('порожній файл і файл у підпапці на місці',
          FileExists(A + PathDelim + 'empty') and FileExists(A + PathDelim + 'sub' + PathDelim + 'z'));
{$IFDEF UNIX}
    Check('біт виконання й символьне посилання збережено',
          IsExec(A + '/run.sh') and (not IsExec(A + '/b.txt')) and IsLink(A + '/link') and
          (LinkTarget(A + '/link') = 'b.txt'));
{$ENDIF}

    { недовірливість }
    Check('наявну папку не перезаписує', not Unpacks(X, A));
    B := Root + PathDelim + 'out2';
    Check('обрізаний архів відхиляється', not Unpacks(Copy(X, 1, Length(X) - 9), B));
    RemoveTree(B);
    Evil := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') + Str8('entry') + Str8('(') +
            Str8('name') + Str8('..') + Str8('node') + Str8('(') + Str8('type') + Str8('regular') +
            Str8('contents') + Str8('x') + Str8(')') + Str8(')') + Str8(')');
    Check('ім''я «..» в архіві відхиляється', not Unpacks(Evil, Root + PathDelim + 'out3'));
    Check('файл поза призначенням не створено', not FileExists(Root + PathDelim + 'x'));
    RemoveTree(Root + PathDelim + 'out3');
  finally
    RemoveTree(Root);
  end;
  if Failed = 0 then
    WriteLn('усі перевірки пройдено')
  else
  begin
    WriteLn('не пройдено: ', Failed);
    Halt(1);
  end;
end;

{ ---------- команди ---------- }

procedure Usage;
begin
  WriteLn(StdErr, 'wsm-nar pack ПАПКА ФАЙЛ.nar | wsm-nar unpack ФАЙЛ.nar ПАПКА | wsm-nar test');
  Halt(2);
end;

var
  F: TFileStream;
begin
  if ParamCount < 1 then
    Usage;
  try
    if ParamStr(1) = 'test' then
      SelfTest
    else if (ParamStr(1) = 'pack') and (ParamCount = 3) then
    begin
      F := TFileStream.Create(ParamStr(3), fmCreate);
      try
        NarPack(ParamStr(2), F);
      finally
        F.Free;
      end;
    end
    else if (ParamStr(1) = 'unpack') and (ParamCount = 3) then
    begin
      F := TFileStream.Create(ParamStr(2), fmOpenRead or fmShareDenyWrite);
      try
        NarUnpack(F, ParamStr(3));
      finally
        F.Free;
      end;
    end
    else
      Usage;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'wsm-nar: ', E.Message);
      Halt(1);
    end;
  end;
end.
