{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ðÅÒÅËÏÄÏ×Õ¤ ÔÅËÓÔ ÎÁ ÍÅÖ¦ ÓÉÓÔÅÍÉ: KOI8-U (RFC 2319, CP 21866) <-> UTF-8.

  ó×Ï¤§ ÔÁÂÌÉÃ¦ ÔÕÔ ÎÅÍÁ¤ - ÂÅÒÅÍÏ ÛÔÁÔÎÉÊ ÐÁËÅÔ Free Pascal. àÎ¦Ô cpkoi8_u
  ÒÅ¤ÓÔÒÕ¤ ËÏÄÏ×Õ ÓÔÏÒ¦ÎËÕ 21866, fpwidestring ÓÔÁ×ÉÔØ ÍÅÎÅÄÖÅÒ ÐÅÒÅÔ×ÏÒÅÎØ,
  ÑËÉÊ ÃÀ ÓÔÏÒ¦ÎËÕ ×Í¦¤, Á ÄÁÌ¦ ÐÒÁÃÀ¤ Ú×ÉÞÁÊÎÅ ÐÅÒÅÔ×ÏÒÅÎÎÑ ÒÑÄË¦×. ôÏÂÔÏ
  ÔÁÂÌÉÃÑ - ÔÁ, ÝÏ ×ÖÅ ¤ × FPC, Á ÎÅ ×ÌÁÓÎÉÊ ×ÁÒ¦ÁÎÔ ËÏÄÕ×ÁÎÎÑ.

  íÅÖÁ fail-closed: Ð¦ÓÌÑ ÐÅÒÅËÏÄÕ×ÁÎÎÑ ¦ÎÓÔÒÕÍÅÎÔ ÐÅÒÅ×¦ÒÑ¤ Ú×ÏÒÏÔÎÅ
  ÐÅÒÅÔ×ÏÒÅÎÎÑ ¦, ÑËÝÏ ×ÏÎÏ ÎÅ ÄÁ¤ ×ÉÈ¦ÄÎÉÈ ÂÁÊÔ¦×, Î¦ÞÏÇÏ ÎÅ ÐÉÛÅ Ê
  ×ÉÈÏÄÉÔØ Ú ËÏÄÏÍ 2. íÏ×ÞÁÚÎÁ ÚÁÍ¦ÎÁ ÎÁ '?' ÚÁÂÏÒÏÎÅÎÁ: ÓÁÍÅ ×ÏÎÁ ÐÓÕ¤
  ÕËÒÁ§ÎÓØËÉÊ ÔÅËÓÔ ÎÅÐÏÍ¦ÔÎÏ. }
program koi8u_iconv;

{$mode objfpc}{$H+}

uses
  cpkoi8_u, fpwidestring, SysUtils;

const
  KOI8UCodePage = 21866;

type
  { òÑÄÏË Ú¦ ÓÔÁÌÏÀ ËÏÄÏ×ÏÀ ÓÔÏÒ¦ÎËÏÀ KOI8-U. óÁÍÅ ÔÉÐ, Á ÎÅ ÇÏÌÉÊ
    AnsiString: ÇÏÌÉÊ ÂÅÒÅ ÓÉÓÔÅÍÕ ÓÔÏÒ¦ÎËÕ Ê ÔÉÈÏ ÐÅÒÅËÏÄÏ×Õ¤ ÎÅ ÔÕÄÉ. }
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
    Fail('ÎÅ ×ÄÁÌÏÓÑ ×¦ÄËÒÉÔÉ ' + Path);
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
    Fail('ÎÅ ×ÄÁÌÏÓÑ ÓÔ×ÏÒÉÔÉ ' + Path);
  Len := Length(Data);
  if Len > 0 then
  begin
    BlockWrite(F, Data[1], Len, Written);
    if Written <> Len then
      Fail('ÚÁÐÉÓ ÏÂ¦Ò×Á×ÓÑ ÎÁ ' + Path);
  end;
  Close(F);
end;

{ ôÉÐÏÇÒÁÆÓØËÁ ÐÕÎËÔÕÁÃ¦Ñ, ÑËÏ§ × KOI8-U ÎÅÍÁ¤: Õ ÎÁÂÏÒ¦ ¤ ÌÉÛÅ ASCII,
  ËÉÒÉÌÉÃÑ Ê ÐÓÅ×ÄÏÇÒÁÆ¦ËÁ. âÅÚ Ã¦¤§ ÚÁÍ¦ÎÉ ÐÅÒÅËÏÄÕ×ÁÎÎÑ ÐÒÏÓÔÏ
  ÎÅÍÏÖÌÉ×Å - ÎÁ Î¦Ê ÓÐ¦ÔËÎÕ×ÓÑ ÐÅÒÛÉÊ ÐÒÏÇ¦Î ÐÏ ÑÄÒÕ: 25 ÔÉÒÅ, 40 ÌÁÐÏË
  ¦ 5 ÓÔÒ¦ÌÏË Õ 15 ÆÁÊÌÁÈ. úÁÍ¦ÎÁ Ñ×ÎÁ Ê ÐÏÒÁÈÏ×ÁÎÁ, ÎÅ ÍÏ×ÞÁÚÎÁ. }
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
    WriteLn(StdErr, 'koi8u-iconv: ÎÏÒÍÁÌ¦ÚÏ×ÁÎÏ ÓÉÍ×ÏÌ¦×: ', Replaced);
  { Fail-closed: ÖÏÄÅÎ ÓÉÍ×ÏÌ ÎÅ ÍÕÓÉÔØ ÚÁÇÕÂÉÔÉÓÑ. ðÏÒ¦×ÎÀ¤ÍÏ ÔÅËÓÔ, Á ÎÅ
    ÂÁÊÔÉ: Ð¦ÓÌÑ ÎÏÒÍÁÌ¦ÚÁÃ¦§ ÂÁÊÔÉ ÚÁËÏÎÎÏ ¦ÎÛ¦. }
  if UnicodeString(Koi8u) <> Norm then
    Fail('ÔÅËÓÔ ÎÅ ÐÒÅÄÓÔÁ×ÉÍÏ × KOI8-U ÂÅÚ ×ÔÒÁÔ');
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
    Fail('×È¦ÄÎ¦ ÂÁÊÔÉ - ÎÅ KOI8-U');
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
    WriteLn(StdErr, '÷ÉËÏÒÉÓÔÁÎÎÑ: koi8u-iconv (--to-koi8u | --to-utf8) ÷è¶ä ÷éè¶ä');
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
