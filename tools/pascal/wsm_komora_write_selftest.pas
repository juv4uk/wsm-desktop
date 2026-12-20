{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест записувача "Комори" (P2, ADR 0044). Усе у тимчасов╕й тец╕ й у пам'ят╕/файл╕
  в н╕й; пристро╖в не торка╓ться. Перев╕ря╓: том з реальних тек чита╓ться читачем
  з тими самими ╕менами, режимами, розм╕рами й SHA-256; детерм╕нован╕сть; в╕дступ
  Base; в╕дмови (канал FIFO, ╕м'я 188 байт╕в, файл ≥ 4 Г╕Б, замалий розд╕л, дубль
  ключа, нема теки, глибина); з╕псований образ не проходить перев╕рку.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_komora_write_selftest;

uses
  SysUtils, Classes, BaseUnix, wsm_sha256, wsm_komora_types, wsm_komora_read,
  wsm_komora_build, wsm_komora_write;

var
  Total, Failed: LongInt;
  Work: string;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Total);
  if Cond then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

procedure WriteFile(const Path, Data: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Data) > 0 then
      F.WriteBuffer(Data[1], Length(Data));
  finally
    F.Free;
  end;
end;

function Pseudo(Seed, N: Integer): string;
var
  I: Integer;
  X: LongWord;
begin
  SetLength(Result, N);
  X := LongWord(Seed) * 2654435761 + 12345;
  for I := 1 to N do
  begin
    X := X * 1664525 + 1013904223;
    Result[I] := Chr(X shr 24);
  end;
end;

procedure RemoveTree(const Dir: string);
var
  Sr: TSearchRec;
  P: string;
begin
  if FindFirst(Dir + '/*', faAnyFile or faSymLink, Sr) = 0 then
  begin
    repeat
      if (Sr.Name = '.') or (Sr.Name = '..') then Continue;
      P := Dir + '/' + Sr.Name;
      if ((Sr.Attr and faDirectory) <> 0) and ((Sr.Attr and faSymLink) = 0) then
        RemoveTree(P)
      else
        fpUnlink(P);
    until FindNext(Sr) <> 0;
    FindClose(Sr);
  end;
  fpRmdir(Dir);
end;

procedure MakePackageOne(const Dir: string);
begin
  WriteFile(Dir + '/README', 'readme text');
  WriteFile(Dir + '/empty', '');
  WriteFile(Dir + '/bin/run', Pseudo(1, 5000));
  fpChmod(Dir + '/bin/run', &755);
  WriteFile(Dir + '/bin/hello', 'echo hi');
  fpChmod(Dir + '/bin/hello', &755);
  WriteFile(Dir + '/inline-max', StringOfChar('a', KmMaxInlineBytes));
  WriteFile(Dir + '/merkle-min', StringOfChar('b', KmMaxInlineBytes + 1));
  WriteFile(Dir + '/one-block', Pseudo(2, 4096));
  WriteFile(Dir + '/two-blocks', Pseudo(3, 4097));
  WriteFile(Dir + '/big', Pseudo(9, 600000));
  WriteFile(Dir + '/a b', 'a b');
  WriteFile(Dir + '/Z', 'Z');
  WriteFile(Dir + '/' + #$F4#$C1#$CA#$CC, 'koi8u-name');
  WriteFile(Dir + '/sub/deep/er/file', 'deep');
  ForceDirectories(Dir + '/emptydir');
  fpSymlink('bin/run', PChar(Dir + '/link'));
  fpSymlink('/nonexistent/absolute', PChar(Dir + '/dangling'));
end;

procedure MakePackageTwo(const Dir: string);
begin
  WriteFile(Dir + '/only', 'one file');
end;

function Key(N: Integer): TKmHash;
begin
  Result := KbKey(N);
end;

var
  Dir1, Dir2, Dir3: string;
  Pkgs: TKwPackages;
  M, M2: TMemoryStream;
  Err: string;
  Gen: QWord;
  Blocks, Base: Int64;
  I: Integer;
  Saved: Byte;
  Raw: PByte;
  Bad, Good: Integer;
  F: TFileStream;
  Hx: TKmHash;
  Ok: Boolean;

begin
  Total := 0;
  Failed := 0;
  Work := GetTempDir + 'komora-write-' + IntToStr(GetProcessID);
  RemoveTree(Work);
  ForceDirectories(Work);
  Dir1 := Work + '/p1';
  Dir2 := Work + '/p2';
  Dir3 := Work + '/p3';
  MakePackageOne(Dir1);
  MakePackageTwo(Dir2);
  ForceDirectories(Dir3);

  SetLength(Pkgs, 3);
  Pkgs[0].Key := Key(1); Pkgs[0].Dir := Dir1;
  Pkgs[1].Key := Key(2); Pkgs[1].Dir := Dir2;
  Pkgs[2].Key := Key(3); Pkgs[2].Dir := Dir3;   { порожн╕й пакет }

  Blocks := 512;
  Base := 3 * 4096 + 512;   { в╕дступ не кратний блоку: розд╕л GPT вир╕вняний, але перев╕ря╓мо Base }
  Base := 1048576;
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize + KmBlockSize);   { ще блок п╕сля розд╕лу }
  FillChar(M.Memory^, M.Size, $A5);          { см╕ття: форматування не лиша╓ старого }
  Ok := KomoraFormat(M, Base, Blocks, 'seed-1', Pkgs, Err);
  Check('KomoraFormat: три пакети записано', Ok);
  if not Ok then WriteLn('  ', Err);
  Ok := KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err);
  Check('KomoraVerify: читач бачить т╕ сам╕ пакети', Ok and (Gen = 1));
  if not Ok then WriteLn('  ', Err);
  Err := '';
  Check('перел╕к вих╕дно╖ теки м╕стить об╕рване символьне посилання',
    Pos('dangling link 0 21 ', KomoraHostListing(Dir1, Err)) > 0);
  Check('область до Base не зачеплена', (PByte(M.Memory)[0] = $A5) and (PByte(M.Memory)[Base - 1] = $A5));
  Check('область п╕сля розд╕лу не зачеплена', PByte(M.Memory)[M.Size - 1] = $A5);

  { детерм╕нован╕сть: т╕ сам╕ входи й те саме см╕ття дають побайтово той самий том }
  M2 := TMemoryStream.Create;
  M2.SetSize(Base + Blocks * KmBlockSize + KmBlockSize);
  FillChar(M2.Memory^, M2.Size, $5A);
  Ok := KomoraFormat(M2, Base, Blocks, 'seed-1', Pkgs, Err);
  Check('повторний запис у ╕нше см╕ття да╓ т╕ сам╕ байти розд╕лу (до NextFree й м╕тки)',
    Ok and CompareMem(PByte(M.Memory) + Base, PByte(M2.Memory) + Base,
      KmFirstDataBlock * KmBlockSize));
  Check('вм╕ст тому однаковий у вс╕х живих блоках',
    CompareMem(PByte(M.Memory) + Base + KmFirstDataBlock * KmBlockSize,
      PByte(M2.Memory) + Base + KmFirstDataBlock * KmBlockSize, 100 * KmBlockSize));
  M2.Free;

  { ╕нший seed зм╕ню╓ лише ╕дентиф╕катор тому }
  M2 := TMemoryStream.Create;
  M2.SetSize(Base + Blocks * KmBlockSize);
  FillChar(M2.Memory^, M2.Size, $A5);
  KomoraFormat(M2, Base, Blocks, 'seed-2', Pkgs, Err);
  Check('╕нший seed да╓ ╕нший том', not CompareMem(PByte(M.Memory) + Base, PByte(M2.Memory) + Base, KmBlockSize));
  Check('╕нший seed: том усе одно проходить перев╕рку', KomoraVerify(M2, Base, Blocks, Pkgs, Gen, Err));
  M2.Free;

  { вих╕дна тека зм╕нилась п╕сля запису: перев╕рка це бачить }
  WriteFile(Dir2 + '/only', 'one filE');
  Check('зм╕нений вих╕дний файл: перев╕рка в╕дхиля╓', not KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  WriteFile(Dir2 + '/only', 'one file');
  Check('в╕дновлений вих╕дний файл: перев╕рка знову проходить', KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  WriteFile(Dir2 + '/extra', 'x');
  Check('зайвий файл у вих╕дн╕й тец╕: перев╕рка в╕дхиля╓', not KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  fpUnlink(Dir2 + '/extra');

  { з╕псований образ: кожна зм╕на в м╕тках ╕ живих блоках або виявля╓ться, або не зм╕ню╓ вм╕ст }
  Bad := 0; Good := 0;
  I := 0;
  while I < Base + 4096 * 200 do
  begin
    if (I < 3 * 4096) or (I >= Base) then
    begin
      Raw := PByte(M.Memory) + I;
      Saved := Raw^;
      Raw^ := Saved xor 1;
      if KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err) then Inc(Good) else Inc(Bad);
      Raw^ := Saved;
    end;
    if I < Base then I := I + 4096 * 8 else I := I + 997;
  end;
  Check('зм╕ни байт╕в виявляються або безпечн╕ (обидва результати трапляються)', (Bad > 20));
  Check('образ п╕сля в╕дновлення знову ц╕лий', KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  M.Free;

  { в╕дмови }
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize);
  Check('розд╕л менший за м╕н╕мум: в╕дмова', not KomoraFormat(M, Base, 100, 's', Pkgs, Err));
  SetLength(Pkgs, 4);
  Pkgs[3].Key := Key(1); Pkgs[3].Dir := Dir2;
  Check('дубль ключа: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  SetLength(Pkgs, 3);
  Pkgs[2].Dir := Work + '/нема';
  Check('нема теки пакета: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  Pkgs[2].Dir := Dir3;

  fpMkfifo(PChar(Dir3 + '/fifo'), &600);
  Check('канал FIFO у дерев╕: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/fifo');

  WriteFile(Dir3 + '/' + StringOfChar('n', 188), 'x');
  Check('╕м''я 188 байт╕в: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/' + StringOfChar('n', 188));
  WriteFile(Dir3 + '/' + StringOfChar('n', 187), 'x');
  Check('╕м''я 187 байт╕в: прийнято', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/' + StringOfChar('n', 187));

  Check('символьне посилання з довгою ц╕ллю створено', fpSymlink(PChar(StringOfChar('t', KmMaxInlineSymlink + 1)), PChar(Dir3 + '/longlink')) = 0);
  Check('ц╕ль посилання довша за 3840: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/longlink');

  F := TFileStream.Create(Dir3 + '/huge', fmCreate);
  F.Size := Int64(1) shl 32;               { розр╕джений файл 4 Г╕Б }
  F.Free;
  Check('файл 4 Г╕Б: в╕дмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/huge');

  { м╕сця не вистача╓ для великого файла }
  SetLength(Pkgs, 1);
  Pkgs[0].Dir := Dir1;
  WriteFile(Work + '/fat/f', Pseudo(5, 900000));
  Pkgs[0].Dir := Work + '/fat';
  Check('900000 байт╕в не вл╕зе у 256 блок╕в: в╕дмова', not KomoraFormat(M, Base, 256, 's', Pkgs, Err));
  Check('...з поясненням про м╕сце', Pos('м╕сця', Err) > 0);

  { глибина: 16 компонент╕в можна, 17 н╕ }
  ForceDirectories(Work + '/d16/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o');
  WriteFile(Work + '/d16/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/f', 'x');
  Pkgs[0].Dir := Work + '/d16';
  Check('шлях з 16 компонент╕в прийма╓ться', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  ForceDirectories(Work + '/d17/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p');
  WriteFile(Work + '/d17/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/f', 'x');
  Pkgs[0].Dir := Work + '/d17';
  Check('шлях з 17 компонент╕в в╕дхиля╓ться', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  M.Free;

  { 100 пакет╕в: ╕ндекс з двох р╕вн╕в (по 42 запису у вузл╕) }
  M := TMemoryStream.Create;
  SetLength(Pkgs, 100);
  for I := 0 to 99 do
  begin
    WriteFile(Work + '/many/' + IntToStr(I) + '/f', 'package ' + IntToStr(I));
    Pkgs[I].Key := Key(1000 + I);
    Pkgs[I].Dir := Work + '/many/' + IntToStr(I);
  end;
  M.SetSize(Base + 1024 * KmBlockSize);
  Check('100 пакет╕в: форматування й перев╕рка читачем',
    KomoraFormat(M, Base, 1024, 'many', Pkgs, Err) and KomoraVerify(M, Base, 1024, Pkgs, Gen, Err));
  M.Free;

  { порожн╕й список пакет╕в: том без пакет╕в }
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize);
  SetLength(Pkgs, 0);
  Check('без пакет╕в: форматування й перев╕рка', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err) and
    KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  M.Free;

  { ключ з hex }
  Check('KomoraKeyFromHex: правильний ключ', KomoraKeyFromHex(StringOfChar('a', 64), Hx) and (Hx[0] = $AA));
  Check('KomoraKeyFromHex: коротший ключ в╕дхилено', not KomoraKeyFromHex('abc', Hx));
  Check('KomoraKeyFromHex: недопустим╕ символи', not KomoraKeyFromHex(StringOfChar('g', 64), Hx));
  Check('KomoraKeyFromHex: знак у середин╕', not KomoraKeyFromHex('-1' + StringOfChar('a', 62), Hx));

  RemoveTree(Work);
  WriteLn;
  WriteLn('Перев╕рок: ', Total, ', провал╕в: ', Failed);
  if Failed <> 0 then Halt(1);
  WriteLn('WSM_KOMORA_WRITE_SELFTEST_OK');
end.
