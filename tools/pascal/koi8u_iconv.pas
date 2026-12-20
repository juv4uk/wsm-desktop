{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перекодовує текст на межі системи: KOI8-U (RFC 2319, CP 21866) <-> UTF-8.

  Своєї таблиці тут немає - беремо штатний пакет Free Pascal. Юніт cpkoi8_u
  реєструє кодову сторінку 21866, fpwidestring ставить менеджер перетворень,
  який цю сторінку вміє, а далі працює звичайне перетворення рядків. Тобто
  таблиця - та, що вже є в FPC, а не власний варіант кодування.

  Межа fail-closed: після перекодування інструмент перевіряє зворотне
  перетворення і, якщо воно не дає вихідних байтів, нічого не пише й
  виходить з кодом 2. Мовчазна заміна на '?' заборонена: саме вона псує
  український текст непомітно. }
program koi8u_iconv;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  cpkoi8_u, fpwidestring, SysUtils;

const
  KOI8UCodePage = 21866;

type
  { Рядок зі сталою кодовою сторінкою KOI8-U. Саме тип, а не голий
    AnsiString: голий бере систему сторінку й тихо перекодовує не туди. }
  TKoi8uString = type AnsiString(KOI8UCodePage);
  TMode = (mNone, mToKoi8u, mToUtf8);

var
  Mode: TMode;
  SourcePath, TargetPath: string;

procedure Fail(const Message: string);
begin
  WriteLn(StdErr, 'koi8u-iconv: ', Message);
  Halt(2);
end;

function ReadWholeFile(const Path: string): RawByteString;
var
  F: File;
  Len, Got: LongInt;
begin
  Assign(F, Path);
  {$I-} Reset(F, 1); {$I+}
  if IOResult <> 0 then
    Fail('не вдалося відкрити ' + Path);
  Len := FileSize(F);
  SetLength(Result, Len);
  if Len > 0 then
  begin
    BlockRead(F, Result[1], Len, Got);
    SetLength(Result, Got);
  end;
  Close(F);
end;

procedure WriteWholeFile(const Path: string; const Data: RawByteString);
var
  F: File;
  Len, Written: LongInt;
begin
  Assign(F, Path);
  {$I-} Rewrite(F, 1); {$I+}
  if IOResult <> 0 then
    Fail('не вдалося створити ' + Path);
  Len := Length(Data);
  if Len > 0 then
  begin
    BlockWrite(F, Data[1], Len, Written);
    if Written <> Len then
      Fail('запис обірвався на ' + Path);
  end;
  Close(F);
end;

{ Типографська пунктуація, якої в KOI8-U немає: у наборі є лише ASCII,
  кирилиця й псевдографіка. Без цієї заміни перекодування просто
  неможливе - на ній спіткнувся перший прогін по ядру: 25 тире, 40 лапок
  і 5 стрілок у 15 файлах. Заміна явна й порахована, не мовчазна. }
function NormalizeForKoi8u(const Source: UnicodeString;
  out Replacements: LongInt): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  Replacements := 0;
  I := 1;
  while I <= Length(Source) do
  begin
    case Source[I] of
      #$2014, #$2013, #$2212:
        begin Result := Result + '-'; Inc(Replacements); end;
      #$00AB, #$00BB, #$201E, #$201C, #$201D, #$2018, #$2019, #$02BC:
        begin Result := Result + '~'; Inc(Replacements); end;
      #$2026:
        begin Result := Result + '...'; Inc(Replacements); end;
      #$2192:
        begin Result := Result + '->'; Inc(Replacements); end;
      #$2116:
        begin Result := Result + 'N'; Inc(Replacements); end;
    else
      Result := Result + Source[I];
    end;
    Inc(I);
  end;
end;

function SameBytes(const A, B: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(A) <> Length(B) then
    Exit;
  for I := 1 to Length(A) do
    if A[I] <> B[I] then
      Exit;
  Result := True;
end;

function Utf8ToKoi8u(const Source: RawByteString): RawByteString;
var
  Wide, Norm: UnicodeString;
  Koi8u: TKoi8uString;
  Replaced: LongInt;
begin
  Wide := UTF8Decode(Source);
  Norm := NormalizeForKoi8u(Wide, Replaced);
  Koi8u := TKoi8uString(Norm);
  Result := RawByteString(Koi8u);
  if Replaced > 0 then
    WriteLn(StdErr, 'koi8u-iconv: нормалізовано символів: ', Replaced);
  { Fail-closed: жоден символ не мусить загубитися. Порівнюємо текст, а не
    байти: після нормалізації байти законно інші. }
  if UnicodeString(Koi8u) <> Norm then
    Fail('текст не представимо в KOI8-U без втрат');
end;

function Koi8uToUtf8(const Source: RawByteString): RawByteString;
var
  Koi8u: TKoi8uString;
  Wide: UnicodeString;
  Back: RawByteString;
begin
  Koi8u := TKoi8uString(Source);
  Wide := UnicodeString(Koi8u);
  Result := UTF8Encode(Wide);
  Back := RawByteString(TKoi8uString(Wide));
  if not SameBytes(Back, Source) then
    Fail('вхідні байти - не KOI8-U');
end;

procedure ParseArguments;
var
  I: LongInt;
begin
  Mode := mNone;
  SourcePath := '';
  TargetPath := '';
  for I := 1 to ParamCount do
  begin
    if ParamStr(I) = '--to-koi8u' then
      Mode := mToKoi8u
    else if ParamStr(I) = '--to-utf8' then
      Mode := mToUtf8
    else if SourcePath = '' then
      SourcePath := ParamStr(I)
    else if TargetPath = '' then
      TargetPath := ParamStr(I);
  end;
  if (Mode = mNone) or (SourcePath = '') or (TargetPath = '') then
  begin
    WriteLn(StdErr, '÷икористання: koi8u-iconv (--to-koi8u | --to-utf8) ÷ХІД ÷ИХІД');
    Halt(64);
  end;
end;

begin
  ParseArguments;
  SetMultiByteConversionCodePage(KOI8UCodePage);
  if Mode = mToKoi8u then
    WriteWholeFile(TargetPath, Utf8ToKoi8u(ReadWholeFile(SourcePath)))
  else
    WriteWholeFile(TargetPath, Koi8uToUtf8(ReadWholeFile(SourcePath)));
end.
