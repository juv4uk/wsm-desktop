{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Розпаковка xz (#1651): еталони від справжнього xz, суми CRC, негативні випадки.
  Аргумент FILE.xz ВИКОНАЄ додатково розпаковку цього файла й надрукує SHA-256 (для ручної звірки
  з `xz -dc FILE | sha256sum`). Нічого не пише, крім пам'яті. }
program bazar_xz_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_xz, bazar_sha256;

{$I bazar_xz_fixtures.inc}

var
  Total, Failed: LongInt;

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

{$I bazar_xz_makexz.inc}

function FromHex(const H: string): string;
var
  I: LongInt;
begin
  SetLength(Result, Length(H) div 2);
  for I := 0 to Length(Result) - 1 do
    Result[I + 1] := Char(StrToInt('$' + Copy(H, I * 2 + 1, 2)));
end;

function Decode(const Xz: string; Max: QWord; out Data, Err: string): Boolean;
var
  Src, Dst: TStringStream;
  W: QWord;
begin
  Src := TStringStream.Create(Xz);
  Dst := TStringStream.Create('');
  try
    Result := XzDecode(Src, Dst, Max, W, Err);
    Data := Dst.DataString;
  finally
    Src.Free;
    Dst.Free;
  end;
end;

procedure Fixtures_Run;
var
  I: LongInt;
  F: TFixture;
  Xz, Data, Err: string;
begin
  for I := 0 to FixtureCount - 1 do
  begin
    F := Fixtures(I);
    Xz := FromHex(F.Hex);
    Check(F.Name + ': розпакування вдається',
      Decode(Xz, QWord(F.Size), Data, Err) and (Err = ''));
    Check(F.Name + ': розмір збігається', Int64(Length(Data)) = F.Size);
    Check(F.Name + ': SHA-256 збігається зі справжнім xz', Sha256String(Data) = F.Sha);
    if F.Size > 0 then
      Check(F.Name + ': ліміт на байт менший відхиляється (бомба)',
        not Decode(Xz, QWord(F.Size) - 1, Data, Err));
  end;
end;

function IndexOfName(const N: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to FixtureCount - 1 do
    if Fixtures(I).Name = N then
      Exit(I);
  Result := -1;
end;

procedure Negative_Run;
var
  F: TFixture;
  Xz, Bad, Data, Err: string;
  I, J, K, Mid, Survived: LongInt;
  Strong: array[0..4] of string;
begin
  F := Fixtures(IndexOfName('lines'));
  Xz := FromHex(F.Hex);
  Mid := Length(Xz) div 2;
  Strong[0] := 'lines';
  Strong[1] := 'multi-block';
  Strong[2] := 'random-uncompressed-chunk';
  Strong[3] := 'lc1-lp2-pb0';
  Strong[4] := 'text-crc32';

  Bad := Xz; Bad[1] := #0;
  Check('хибний підпис відхиляється', (not Decode(Bad, 1 shl 20, Data, Err)) and (Err <> ''));
  Bad := Xz; Bad[8] := Char(Ord(Bad[8]) xor 1);
  Check('змінені прапорці заголовка (CRC заголовка) відхиляються', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Copy(Xz, 1, Length(Xz) - 1);
  Check('обрізаний на байт відхиляється', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Copy(Xz, 1, Mid);
  Check('обрізаний навпіл відхиляється', not Decode(Bad, 1 shl 20, Data, Err));
  Check('лише заголовок відхиляється', not Decode(Copy(Xz, 1, 12), 1 shl 20, Data, Err));
  Check('порожній вхід відхиляється', not Decode('', 1 shl 20, Data, Err));
  Bad := Xz + #0;
  Check('зайвий байт після потоку відхиляється',
    (not Decode(Bad, 1 shl 20, Data, Err)) and (Pos('зайві', Err) > 0));
  Bad := Xz + Xz;
  Check('два потоки поспіль відхиляються', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Xz; Bad[Length(Xz)] := 'Y';
  Check('хибний кінцевий підпис відхиляється', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Xz; Bad[Length(Xz) - 7] := Char(Ord(Bad[Length(Xz) - 7]) xor $40);
  Check('змінений розмір у підвалі відхиляється', not Decode(Bad, 1 shl 20, Data, Err));

  { Кожен окремий біт кожного байта: у потоці з перевіркою CRC жодне пошкодження не мусить пройти.
    Кожне поле контейнера покрите або CRC, або нульовим вирівнюванням, або звіркою з індексом. }
  for J := 0 to 4 do
  begin
    F := Fixtures(IndexOfName(Strong[J]));
    Xz := FromHex(F.Hex);
    Survived := 0;
    for I := 0 to Length(Xz) - 1 do
      for K := 0 to 7 do
      begin
        Bad := Xz;
        Bad[I + 1] := Char(Ord(Bad[I + 1]) xor (1 shl K));
        if Decode(Bad, 1 shl 20, Data, Err) then
        begin
          Inc(Survived);
          if Survived <= 3 then
            WriteLn('      ', F.Name, ': біт ', K, ' байта ', I, ' не викликав відмови');
        end;
      end;
    Check(F.Name + ': жоден із ' + IntToStr(Length(Xz) * 8) + ' одиночних бітових пошкоджень не проходить',
      Survived = 0);
  end;

  F := Fixtures(IndexOfName('text-none'));
  Xz := FromHex(F.Hex);
  Bad := Xz; Bad[Length(Xz) - 20] := Char(Ord(Bad[Length(Xz) - 20]) xor $01);
  Check('без перевірки блоку: пошкодження індексу відхиляється', not Decode(Bad, 1 shl 20, Data, Err));
end;

procedure File_Run(const Path: string);
var
  F: TFileStream;
  M: TMemoryStream;
  W: QWord;
  Err: string;
  Ok: Boolean;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  M := TMemoryStream.Create;
  try
    Ok := XzDecode(F, M, QWord(1) shl 33, W, Err);
    if not Ok then
    begin
      WriteLn('помилка: ', Err);
      Halt(1);
    end;
    M.Position := 0;
    WriteLn('розпаковано ', W, ' байт, sha256 ', Sha256Stream(M));
  finally
    F.Free;
    M.Free;
  end;
end;

procedure Container_Run;
var
  Data, Out_, Err, Msg: string;
  I: LongInt;
begin
  Data := 'Контейнер xz: перевірка полів, а не лише CRC. ' + StringOfChar('x', 70000);
  Check('еталонний контейнер без стиснення розпаковується',
    Decode(MakeXz(Data), Length(Data), Out_, Err) and (Out_ = Data));
  Check('заголовок блоку з правильними розмірами приймається',
    Decode(MakeXzMode(Data, XzModeHdrSizesOk), Length(Data), Out_, Err) and (Out_ = Data));
  Check('порожні дані в контейнері без стиснення',
    Decode(MakeXz(''), 10, Out_, Err) and (Out_ = ''));
  for I := XzModeIndexUnpadded to XzModeHdrComp do
  begin
    Msg := 'режим підміни ' + IntToStr(I);
    Check(Msg + ': підмінене поле при правильних CRC відхиляється',
      (not Decode(MakeXzMode(Data, I), Length(Data), Out_, Err)) and (Err <> ''));
  end;
  Check('індекс: хибний unpadded size називається в помилці',
    (not Decode(MakeXzMode(Data, XzModeIndexUnpadded), Length(Data), Out_, Err)) and (Pos('індексу', Err) > 0));
  Check('підвал: хибний backward size називається в помилці',
    (not Decode(MakeXzMode(Data, XzModeBackward), Length(Data), Out_, Err)) and (Pos('розмір індексу', Err) > 0));
  Check('підвал: чужі прапорці називаються в помилці',
    (not Decode(MakeXzMode(Data, XzModeFooterFlags), Length(Data), Out_, Err)) and (Pos('прапорці', Err) > 0));
  Check('заголовок: хибний нестиснений розмір називається в помилці',
    (not Decode(MakeXzMode(Data, XzModeHdrUncomp), Length(Data) + 5, Out_, Err)) and (Pos('нестиснений', Err) > 0));
  Check('заголовок: хибний стиснений розмір називається в помилці',
    (not Decode(MakeXzMode(Data, XzModeHdrComp), Length(Data), Out_, Err)) and (Pos('стиснений', Err) > 0));
end;

procedure Crc_Run;
var
  S: string;
begin
  S := '123456789';
  Check('CRC32 знаний вектор 123456789', XzCrc32(S[1], 9, 0) = LongWord($CBF43926));
  Check('CRC64 знаний вектор 123456789', XzCrc64(S[1], 9, 0) = QWord($995DC9BBDF1939FA));
  Check('CRC32 по частинах = одним викликом',
    XzCrc32(S[5], 5, XzCrc32(S[1], 4, 0)) = LongWord($CBF43926));
  Check('CRC64 по частинах = одним викликом',
    XzCrc64(S[5], 5, XzCrc64(S[1], 4, 0)) = QWord($995DC9BBDF1939FA));
end;

begin
  Total := 0;
  Failed := 0;
  if ParamCount = 1 then
  begin
    File_Run(ParamStr(1));
    Exit;
  end;
  Crc_Run;
  Container_Run;
  Fixtures_Run;
  Negative_Run;
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_XZ_SELFTEST_OK');
end.
