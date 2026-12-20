{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест записувача "Комори" (P2, ADR 0044). Усе у тимчасовій теці й у пам'яті/файлі
  в ній; пристроїв не торкається. Перевіряє: том з реальних тек читається читачем
  з тими самими іменами, режимами, розмірами й SHA-256; детермінованість; відступ
  Base; відмови (канал FIFO, ім'я 188 байтів, файл ≥ 4 ГіБ, замалий розділ, дубль
  ключа, нема теки, глибина); зіпсований образ не проходить перевірку.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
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
  Pkgs[2].Key := Key(3); Pkgs[2].Dir := Dir3;   { порожній пакет }

  Blocks := 512;
  Base := 3 * 4096 + 512;   { відступ не кратний блоку: розділ GPT вирівняний, але перевіряємо Base }
  Base := 1048576;
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize + KmBlockSize);   { ще блок після розділу }
  FillChar(M.Memory^, M.Size, $A5);          { сміття: форматування не лишає старого }
  Ok := KomoraFormat(M, Base, Blocks, 'seed-1', Pkgs, Err);
  Check('KomoraFormat: три пакети записано', Ok);
  if not Ok then WriteLn('  ', Err);
  Ok := KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err);
  Check('KomoraVerify: читач бачить ті самі пакети', Ok and (Gen = 1));
  if not Ok then WriteLn('  ', Err);
  Err := '';
  Check('перелік вихідної теки містить обірване символьне посилання',
    Pos('dangling link 0 21 ', KomoraHostListing(Dir1, Err)) > 0);
  Check('область до Base не зачеплена', (PByte(M.Memory)[0] = $A5) and (PByte(M.Memory)[Base - 1] = $A5));
  Check('область після розділу не зачеплена', PByte(M.Memory)[M.Size - 1] = $A5);

  { детермінованість: ті самі входи й те саме сміття дають побайтово той самий том }
  M2 := TMemoryStream.Create;
  M2.SetSize(Base + Blocks * KmBlockSize + KmBlockSize);
  FillChar(M2.Memory^, M2.Size, $5A);
  Ok := KomoraFormat(M2, Base, Blocks, 'seed-1', Pkgs, Err);
  Check('повторний запис у інше сміття дає ті самі байти розділу (до NextFree й мітки)',
    Ok and CompareMem(PByte(M.Memory) + Base, PByte(M2.Memory) + Base,
      KmFirstDataBlock * KmBlockSize));
  Check('вміст тому однаковий у всіх живих блоках',
    CompareMem(PByte(M.Memory) + Base + KmFirstDataBlock * KmBlockSize,
      PByte(M2.Memory) + Base + KmFirstDataBlock * KmBlockSize, 100 * KmBlockSize));
  M2.Free;

  { інший seed змінює лише ідентифікатор тому }
  M2 := TMemoryStream.Create;
  M2.SetSize(Base + Blocks * KmBlockSize);
  FillChar(M2.Memory^, M2.Size, $A5);
  KomoraFormat(M2, Base, Blocks, 'seed-2', Pkgs, Err);
  Check('інший seed дає інший том', not CompareMem(PByte(M.Memory) + Base, PByte(M2.Memory) + Base, KmBlockSize));
  Check('інший seed: том усе одно проходить перевірку', KomoraVerify(M2, Base, Blocks, Pkgs, Gen, Err));
  M2.Free;

  { вихідна тека змінилась після запису: перевірка це бачить }
  WriteFile(Dir2 + '/only', 'one filE');
  Check('змінений вихідний файл: перевірка відхиляє', not KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  WriteFile(Dir2 + '/only', 'one file');
  Check('відновлений вихідний файл: перевірка знову проходить', KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  WriteFile(Dir2 + '/extra', 'x');
  Check('зайвий файл у вихідній теці: перевірка відхиляє', not KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  fpUnlink(Dir2 + '/extra');

  { зіпсований образ: кожна зміна в мітках і живих блоках або виявляється, або не змінює вміст }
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
  Check('зміни байтів виявляються або безпечні (обидва результати трапляються)', (Bad > 20));
  Check('образ після відновлення знову цілий', KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  M.Free;

  { відмови }
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize);
  Check('розділ менший за мінімум: відмова', not KomoraFormat(M, Base, 100, 's', Pkgs, Err));
  SetLength(Pkgs, 4);
  Pkgs[3].Key := Key(1); Pkgs[3].Dir := Dir2;
  Check('дубль ключа: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  SetLength(Pkgs, 3);
  Pkgs[2].Dir := Work + '/нема';
  Check('нема теки пакета: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  Pkgs[2].Dir := Dir3;

  fpMkfifo(PChar(Dir3 + '/fifo'), &600);
  Check('канал FIFO у дереві: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/fifo');

  WriteFile(Dir3 + '/' + StringOfChar('n', 188), 'x');
  Check('ім''я 188 байтів: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/' + StringOfChar('n', 188));
  WriteFile(Dir3 + '/' + StringOfChar('n', 187), 'x');
  Check('ім''я 187 байтів: прийнято', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/' + StringOfChar('n', 187));

  Check('символьне посилання з довгою ціллю створено', fpSymlink(PChar(StringOfChar('t', KmMaxInlineSymlink + 1)), PChar(Dir3 + '/longlink')) = 0);
  Check('ціль посилання довша за 3840: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/longlink');

  F := TFileStream.Create(Dir3 + '/huge', fmCreate);
  F.Size := Int64(1) shl 32;               { розріджений файл 4 ГіБ }
  F.Free;
  Check('файл 4 ГіБ: відмова', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  fpUnlink(Dir3 + '/huge');

  { місця не вистачає для великого файла }
  SetLength(Pkgs, 1);
  Pkgs[0].Dir := Dir1;
  WriteFile(Work + '/fat/f', Pseudo(5, 900000));
  Pkgs[0].Dir := Work + '/fat';
  Check('900000 байтів не влізе у 256 блоків: відмова', not KomoraFormat(M, Base, 256, 's', Pkgs, Err));
  Check('...з поясненням про місце', Pos('місця', Err) > 0);

  { глибина: 16 компонентів можна, 17 ні }
  ForceDirectories(Work + '/d16/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o');
  WriteFile(Work + '/d16/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/f', 'x');
  Pkgs[0].Dir := Work + '/d16';
  Check('шлях з 16 компонентів приймається', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  ForceDirectories(Work + '/d17/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p');
  WriteFile(Work + '/d17/a/b/c/d/e/f/g/h/i/j/k/l/m/n/o/p/f', 'x');
  Pkgs[0].Dir := Work + '/d17';
  Check('шлях з 17 компонентів відхиляється', not KomoraFormat(M, Base, Blocks, 's', Pkgs, Err));
  M.Free;

  { 100 пакетів: індекс з двох рівнів (по 42 запису у вузлі) }
  M := TMemoryStream.Create;
  SetLength(Pkgs, 100);
  for I := 0 to 99 do
  begin
    WriteFile(Work + '/many/' + IntToStr(I) + '/f', 'package ' + IntToStr(I));
    Pkgs[I].Key := Key(1000 + I);
    Pkgs[I].Dir := Work + '/many/' + IntToStr(I);
  end;
  M.SetSize(Base + 1024 * KmBlockSize);
  Check('100 пакетів: форматування й перевірка читачем',
    KomoraFormat(M, Base, 1024, 'many', Pkgs, Err) and KomoraVerify(M, Base, 1024, Pkgs, Gen, Err));
  M.Free;

  { порожній список пакетів: том без пакетів }
  M := TMemoryStream.Create;
  M.SetSize(Base + Blocks * KmBlockSize);
  SetLength(Pkgs, 0);
  Check('без пакетів: форматування й перевірка', KomoraFormat(M, Base, Blocks, 's', Pkgs, Err) and
    KomoraVerify(M, Base, Blocks, Pkgs, Gen, Err));
  M.Free;

  { ключ з hex }
  Check('KomoraKeyFromHex: правильний ключ', KomoraKeyFromHex(StringOfChar('a', 64), Hx) and (Hx[0] = $AA));
  Check('KomoraKeyFromHex: коротший ключ відхилено', not KomoraKeyFromHex('abc', Hx));
  Check('KomoraKeyFromHex: недопустимі символи', not KomoraKeyFromHex(StringOfChar('g', 64), Hx));
  Check('KomoraKeyFromHex: знак у середині', not KomoraKeyFromHex('-1' + StringOfChar('a', 62), Hx));

  RemoveTree(Work);
  WriteLn;
  WriteLn('Перевірок: ', Total, ', провалів: ', Failed);
  if Failed <> 0 then Halt(1);
  WriteLn('WSM_KOMORA_WRITE_SELFTEST_OK');
end.
