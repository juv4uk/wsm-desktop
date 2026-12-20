{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Розпаковка xz (#1651): еталони в╕д справжнього xz, суми CRC, негативн╕ випадки.
  Аргумент FILE.xz ВИКОНА╢ додатково розпаковку цього файла й надруку╓ SHA-256 (для ручно╖ зв╕рки
  з `xz -dc FILE | sha256sum`). Н╕чого не пише, кр╕м пам'ят╕. }
program bazar_xz_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
    Check(F.Name + ': розпакування вда╓ться',
      Decode(Xz, QWord(F.Size), Data, Err) and (Err = ''));
    Check(F.Name + ': розм╕р зб╕га╓ться', Int64(Length(Data)) = F.Size);
    Check(F.Name + ': SHA-256 зб╕га╓ться з╕ справжн╕м xz', Sha256String(Data) = F.Sha);
    if F.Size > 0 then
      Check(F.Name + ': л╕м╕т на байт менший в╕дхиля╓ться (бомба)',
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
  Check('хибний п╕дпис в╕дхиля╓ться', (not Decode(Bad, 1 shl 20, Data, Err)) and (Err <> ''));
  Bad := Xz; Bad[8] := Char(Ord(Bad[8]) xor 1);
  Check('зм╕нен╕ прапорц╕ заголовка (CRC заголовка) в╕дхиляються', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Copy(Xz, 1, Length(Xz) - 1);
  Check('обр╕заний на байт в╕дхиля╓ться', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Copy(Xz, 1, Mid);
  Check('обр╕заний навп╕л в╕дхиля╓ться', not Decode(Bad, 1 shl 20, Data, Err));
  Check('лише заголовок в╕дхиля╓ться', not Decode(Copy(Xz, 1, 12), 1 shl 20, Data, Err));
  Check('порожн╕й вх╕д в╕дхиля╓ться', not Decode('', 1 shl 20, Data, Err));
  Bad := Xz + #0;
  Check('зайвий байт п╕сля потоку в╕дхиля╓ться',
    (not Decode(Bad, 1 shl 20, Data, Err)) and (Pos('зайв╕', Err) > 0));
  Bad := Xz + Xz;
  Check('два потоки посп╕ль в╕дхиляються', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Xz; Bad[Length(Xz)] := 'Y';
  Check('хибний к╕нцевий п╕дпис в╕дхиля╓ться', not Decode(Bad, 1 shl 20, Data, Err));
  Bad := Xz; Bad[Length(Xz) - 7] := Char(Ord(Bad[Length(Xz) - 7]) xor $40);
  Check('зм╕нений розм╕р у п╕двал╕ в╕дхиля╓ться', not Decode(Bad, 1 shl 20, Data, Err));

  { Кожен окремий б╕т кожного байта: у потоц╕ з перев╕ркою CRC жодне пошкодження не мусить пройти.
    Кожне поле контейнера покрите або CRC, або нульовим вир╕внюванням, або зв╕ркою з ╕ндексом. }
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
            WriteLn('      ', F.Name, ': б╕т ', K, ' байта ', I, ' не викликав в╕дмови');
        end;
      end;
    Check(F.Name + ': жоден ╕з ' + IntToStr(Tested) + ' одиночних б╕тових пошкоджень не проходить',
      Survived = 0);
  end;

  F := Fixtures(IndexOfName('text-none'));
  Xz := FromHex(F.Hex);
  Bad := Xz; Bad[Length(Xz) - 20] := Char(Ord(Bad[Length(Xz) - 20]) xor $01);
  Check('без перев╕рки блоку: пошкодження ╕ндексу в╕дхиля╓ться', not Decode(Bad, 1 shl 20, Data, Err));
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
  Data := 'Контейнер xz: перев╕рка пол╕в, а не лише CRC. ' + StringOfChar('x', 70000);
  Check('еталонний контейнер без стиснення розпакову╓ться',
    Decode(MakeXz(Data), Length(Data), Out_, Err) and (Out_ = Data));
  Check('заголовок блоку з правильними розм╕рами прийма╓ться',
    Decode(MakeXzMode(Data, XzModeHdrSizesOk), Length(Data), Out_, Err) and (Out_ = Data));
  Check('порожн╕ дан╕ в контейнер╕ без стиснення',
    Decode(MakeXz(''), 10, Out_, Err) and (Out_ = ''));
  for I := XzModeIndexUnpadded to XzModeHdrComp do
  begin
    Msg := 'режим п╕дм╕ни ' + IntToStr(I);
    Check(Msg + ': п╕дм╕нене поле при правильних CRC в╕дхиля╓ться',
      (not Decode(MakeXzMode(Data, I), Length(Data), Out_, Err)) and (Err <> ''));
  end;
  Check('╕ндекс: хибний unpadded size назива╓ться в помилц╕',
    (not Decode(MakeXzMode(Data, XzModeIndexUnpadded), Length(Data), Out_, Err)) and (Pos('╕ндексу', Err) > 0));
  Check('п╕двал: хибний backward size назива╓ться в помилц╕',
    (not Decode(MakeXzMode(Data, XzModeBackward), Length(Data), Out_, Err)) and (Pos('розм╕р ╕ндексу', Err) > 0));
  Check('п╕двал: чуж╕ прапорц╕ називаються в помилц╕',
    (not Decode(MakeXzMode(Data, XzModeFooterFlags), Length(Data), Out_, Err)) and (Pos('прапорц╕', Err) > 0));
  Check('заголовок: хибний нестиснений розм╕р назива╓ться в помилц╕',
    (not Decode(MakeXzMode(Data, XzModeHdrUncomp), Length(Data) + 5, Out_, Err)) and (Pos('нестиснений', Err) > 0));
  Check('заголовок: хибний стиснений розм╕р назива╓ться в помилц╕',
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
      WriteLn('      оч╕кувано "', Needle, '", отримано "', Err, '"');
  end;

begin
  Crc64Flags := #0#4;
  Expect('ф╕льтр, що не LZMA2, в╕дхиля╓ться з назвою причини',
    MakeXzRaw(Crc64Flags, #0#$03#1#0, #0), 'ф╕льтр');
  Expect('к╕лька ф╕льтр╕в у блоц╕ в╕дхиляються',
    MakeXzRaw(Crc64Flags, #1#$03#1#0#$21#1#$10, #0), 'один ф╕льтр');
  Expect('словник понад межу в╕дхиля╓ться до вид╕лення пам''ят╕',
    MakeXzRaw(Crc64Flags, #0#$21#1#40, #0), 'завеликий');
  Expect('байт словника понад 40 в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#41, #0), 'розм╕р словника');
  Expect('перев╕рка SHA-256 не п╕дтримана й названа',
    MakeXzRaw(#0#10, #0#$21#1#$10, #0), 'не п╕дтримана');
  Expect('нев╕домий тип перев╕рки в╕дхиля╓ться',
    MakeXzRaw(#0#2, #0#$21#1#$10, #0), 'не п╕дтримана');
  Expect('зарезервован╕ прапорц╕ потоку (перший байт) в╕дхиляються',
    MakeXzRaw(#1#4, #0#$21#1#$10, #0), 'зарезервован╕');
  Expect('зарезервован╕ прапорц╕ потоку (старший н╕ббл) в╕дхиляються',
    MakeXzRaw(#0#$14, #0#$21#1#$10, #0), 'зарезервован╕');
  Expect('чанк LZMA з lc+lp понад 4 в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#0#4#13#0#0#0#0#0#0), 'lc+lp');
  Expect('байт властивостей LZMA понад межу в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#0#4#225#0#0#0#0#0#0), 'властивост╕');
  Expect('LZMA-чанк без властивостей п╕сля скидання словника в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #1#0#0'a'#$80#0#0#0#4#0#0#0#0#0#0), 'без властивостей');
  Expect('перший чанк без скидання словника в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #2#0#0'a'#0), 'не скида╓ словник');
  Expect('нев╕домий керувальний байт LZMA2 в╕дхиля╓ться',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #1#0#0'a'#3#0#0'a'#0), 'керувальний');
  Expect('LZMA-чанк завеликого розм╕ру даних чита╓ за к╕нець потоку',
    MakeXzRaw(Crc64Flags, #0#$21#1#$10, #$E0#0#0#$FF#$FF#93), 'к╕нець');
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
  WriteLn('перев╕рок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_XZ_SELFTEST_OK');
end.
