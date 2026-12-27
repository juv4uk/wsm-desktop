{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Розпаковка xz (#1651): еталони від справжнього xz, суми CRC, негативні випадки.
  Аргумент FILE.xz ВИКОНАЄ додатково розпаковку цього файла й надрукує SHA-256 (для ручної звірки
  з `xz -dc FILE | sha256sum`). Нічого не пише, крім пам'яті. }
program bazar_xz_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_xz, bazar_sha256, cwstring, wsm_utf8_locale;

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
  Buf: string;
begin
  { Кісточка не присвоює елемент імені функції: спершу місцева змінна. }
  SetLength(Buf, Length(H) div 2);
  for I := 0 to Length(Buf) - 1 do
    Buf[I + 1] := Char(StrToInt('$' + Copy(H, I * 2 + 1, 2)));
  FromHex := Buf;
end;

function Decode(const Xz: string; Max: QWord; var Data, Err: string): Boolean;
var
  Src, Dst: TStringStream;
  W: QWord;
begin
  { У FPC mode немає try..finally (#3417): потоки звільняються явно. }
  Src := TStringStream.Create(Xz);
  Dst := TStringStream.Create('');
  Decode := XzDecode(Src, Dst, Max, W, Err);
  Data := Dst.DataString;
  Src.Free;
  Dst.Free;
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
  IndexOfName := -1;
end;

procedure Negative_Run;
var
  F: TFixture;
  Xz, Bad, Data, Err: string;
  I, J, K, Mid, Survived, Tested: LongInt;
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
    Tested := 0;
    for I := 0 to Length(Xz) - 1 do
      for K := 0 to 7 do
        if (J = 0) or (J = 4) or (K = I mod 8) then
        begin
        Inc(Tested);
        Bad := Xz;
        Bad[I + 1] := Char(Ord(Bad[I + 1]) xor (1 shl K));
        if Decode(Bad, QWord(F.Size) + 64, Data, Err) then
        begin
          Inc(Survived);
          if Survived <= 3 then
            WriteLn('      ', F.Name, ': біт ', K, ' байта ', I, ' не викликав відмови');
        end;
      end;
    Check(F.Name + ': жоден із ' + IntToStr(Tested) + ' одиночних бітових пошкоджень не проходить',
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
  Ok := XzDecode(F, M, QWord(1) shl 33, W, Err);
  if not Ok then
  begin
    WriteLn('помилка: ', Err);
    Halt(1);
  end;
  M.Position := 0;
  WriteLn('розпаковано ', W, ' байт, sha256 ', Sha256Stream(M));
  F.Free;
  M.Free;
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

procedure Raw_Run;
var
  Out_, Err: string;
  Crc64Flags: string;

  procedure Expect(const Name, Stream, Needle: string);
  begin
    Check(Name, (not Decode(Stream, 1 shl 16, Out_, Err)) and (Pos(Needle, Err) > 0));
    if Pos(Needle, Err) = 0 then
      WriteLn('      очікувано "', Needle, '", отримано "', Err, '"');
  end;

begin
  Crc64Flags := #0#4;
  Expect('фільтр, що не LZMA2, відхиляється з назвою причини',
    MakeXzRaw(Crc64Flags, #0#$03#1#0, #0), 'фільтр');
  Expect('кілька фільтрів у блоці відхиляються',
    MakeXzRaw(Crc64Flags, #1#$03#1#0#$21#1#$10, #0), 'один фільтр');
  Expect('словник понад межу відхиляється до виділення пам''яті',
    MakeXzRaw(Crc64Flags, #0#$21#1#40, #0), 'завеликий');
  Expect('байт словника понад 40 відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#41, #0), 'розмір словника');
  Expect('перевірка SHA-256 не підтримана й названа',
    MakeXzRaw(#0#10, #0#$21#1#$10, #0), 'не підтримана');
  Expect('невідомий тип перевірки відхиляється',
    MakeXzRaw(#0#2, #0#$21#1#$10, #0), 'не підтримана');
  Expect('зарезервовані прапорці потоку (перший байт) відхиляються',
    MakeXzRaw(#1#4, #0#$21#1#$10, #0), 'зарезервовані');
  Expect('зарезервовані прапорці потоку (старший ніббл) відхиляються',
    MakeXzRaw(#0#$14, #0#$21#1#$10, #0), 'зарезервовані');
  Expect('чанк LZMA з lc+lp понад 4 відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#0#4#13#0#0#0#0#0#0), 'lc+lp');
  Expect('байт властивостей LZMA понад межу відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#0#4#225#0#0#0#0#0#0), 'властивості');
  Expect('LZMA-чанк без властивостей після скидання словника відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #1#0#0'a'#$80#0#0#0#4#0#0#0#0#0#0), 'без властивостей');
  Expect('перший чанк без скидання словника відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #2#0#0'a'#0), 'не скидає словник');
  Expect('невідомий керувальний байт LZMA2 відхиляється',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #1#0#0'a'#3#0#0'a'#0), 'керувальний');
  Expect('LZMA-чанк завеликого розміру даних читає за кінець потоку',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#$FF#$FF#93), 'кінець');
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
  Raw_Run;
  Fixtures_Run;
  Negative_Run;
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_XZ_SELFTEST_OK');
end.
