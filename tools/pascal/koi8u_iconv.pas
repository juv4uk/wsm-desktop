{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перекодову╓ текст на меж╕ системи: KOI8-U (RFC 2319, CP 21866) <-> UTF-8.

  Сво╓╖ таблиц╕ тут нема╓ - беремо штатний пакет Free Pascal. Юн╕т cpkoi8_u
  ре╓стру╓ кодову стор╕нку 21866, fpwidestring ставить менеджер перетворень,
  який цю стор╕нку вм╕╓, а дал╕ працю╓ звичайне перетворення рядк╕в. Тобто
  таблиця - та, що вже ╓ в FPC, а не власний вар╕ант кодування.

  Межа fail-closed: п╕сля перекодування ╕нструмент перев╕ря╓ зворотне
  перетворення ╕, якщо воно не да╓ вих╕дних байт╕в, н╕чого не пише й
  виходить з кодом 2. Мовчазна зам╕на на '?' заборонена: саме вона псу╓
  укра╖нський текст непом╕тно. }
program koi8u_iconv;

{$mode objfpc}{$H+}

uses
  cpkoi8_u, fpwidestring, SysUtils;

const
  KOI8UCodePage = 21866;

type
  { Рядок з╕ сталою кодовою стор╕нкою KOI8-U. Саме тип, а не голий
    AnsiString: голий бере систему стор╕нку й тихо перекодову╓ не туди. }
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
    Fail(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' ' + Path);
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
    Fail(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' ' + Path);
  Len := Length(Data);
  if Len > 0 then
  begin
    BlockWrite(F, Data[1], Len, Written);
    if Written <> Len then
      Fail(#$DA#$C1#$D0#$C9#$D3' '#$CF#$C2#$A6#$D2#$D7#$C1#$D7#$D3#$D1' '#$CE#$C1' ' + Path);
  end;
  Close(F);
end;

{ Типографська пунктуац╕я, яко╖ в KOI8-U нема╓: у набор╕ ╓ лише ASCII,
  кирилиця й псевдограф╕ка. Без ц╕╓╖ зам╕ни перекодування просто
  неможливе - на н╕й сп╕ткнувся перший прог╕н по ядру: 25 тире, 40 лапок
  ╕ 5 стр╕лок у 15 файлах. Зам╕на явна й порахована, не мовчазна. }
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
    WriteLn(StdErr, 'koi8u-iconv: '#$CE#$CF#$D2#$CD#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$CF' '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7': ', Replaced);
  { Fail-closed: жоден символ не мусить загубитися. Пор╕вню╓мо текст, а не
    байти: п╕сля нормал╕зац╕╖ байти законно ╕нш╕. }
  if UnicodeString(Koi8u) <> Norm then
    Fail(#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$D0#$D2#$C5#$C4#$D3#$D4#$C1#$D7#$C9#$CD#$CF' '#$D7' KOI8-U '#$C2#$C5#$DA' '#$D7#$D4#$D2#$C1#$D4);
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
    Fail(#$D7#$C8#$A6#$C4#$CE#$A6' '#$C2#$C1#$CA#$D4#$C9' '#$2D' '#$CE#$C5' KOI8-U');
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
    WriteLn(StdErr, #$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': koi8u-iconv (--to-koi8u | --to-utf8) '#$F7#$E8#$B6#$E4' '#$F7#$E9#$E8#$B6#$E4);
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
