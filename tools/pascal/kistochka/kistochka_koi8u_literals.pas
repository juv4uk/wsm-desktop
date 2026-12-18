{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ áÕÄÉÔ ÔÅËÓÔÏ×ÉÈ Ì¦ÔÅÒÁÌ¦× Õ ÄÖÅÒÅÌÁÈ ÓÉÓÔÅÍÉ: ÓË¦ÌØËÉ Ú ÎÉÈ ÎÅÓÕÔØ UTF-8.

  ÷ËÁÚ¦×ËÁ ×ÌÁÓÎÉËÁ #2506: ÕÓÅÒÅÄÉÎ¦ ÷ÉÛÎ¦ ÔÅËÓÔ - ÂÁÊÔÉ KOI8-U, Á UTF-8
  ÌÉÛÁ¤ÔØÓÑ Ô¦ÌØËÉ ÎÁ ÍÅÖÁÈ ¦Ú ÚÏ×Î¦ÛÎ¦ÍÉ ÆÏÒÍÁÔÁÍÉ. ëÏÍÅÎÔÁÒ¦ Ê ÄÏËÕÍÅÎÔÉ
  ÃÅ ÎÅ ÓÔÏÓÕ¤ÔØÓÑ, ÔÏÍÕ ÒÁÈÕ¤ÍÏ ÎÅ "ÒÑÄËÉ Ú ËÉÒÉÌÉÃÅÀ", Á ÓÁÍÅ ×Í¦ÓÔ
  ÒÑÄËÏ×ÉÈ Ì¦ÔÅÒÁÌ¦×: §ÈÎ¦ ÂÁÊÔÉ ÐÏÔÒÁÐÌÑÀÔØ × ÏÂÒÁÚ ¦ × ÐÏÒ¦×ÎÑÎÎÑ Ú FPC.

  ìÅËÓÅÒ ë¦ÓÔÏÞËÉ ×ÖÅ ÚÎÁ¤, ÄÅ ÒÑÄÏË, Á ÄÅ ËÏÍÅÎÔÁÒ ÞÉ ÁÐÏÓÔÒÏÆ Õ ÓÌÏ×¦
  ("¦Í'Ñ"), ÔÏÍÕ ÞÕÖÉÊ ÓËÁÎÅÒ ÔÕÔ ÎÅ ÐÏÔÒ¦ÂÅÎ - ÃÅ ¦ ¤ Ú×¦ÒËÁ ÎÁÛÉÍ ÖÅ
  ÌÅËÓÅÒÏÍ.

  äÒÕË: ÐÏ ÏÄÎÏÍÕ ÒÑÄËÕ ÎÁ ÆÁÊÌ ¦Ú ÎÅÎÕÌØÏ×ÉÍ ÞÉÓÌÏÍ, ÐÏÔ¦Í Ð¦ÄÓÕÍÏË
  `KOI8U_LITERALS files=N literals=M sequences=K`. ëÏÄ ×ÉÈÏÄÕ 0 ÚÁ×ÖÄÉ:
  ÃÅ ×ÉÍ¦Ò, Á ÎÅ ÇÅÊÔ. çÅÊÔ - `scripts/check-koi8u-literals.sh`. }
{$mode objfpc}{$H+}
program kistochka_koi8u_literals;

uses
  SysUtils, Classes, kistochka_lexer;

var
  FilesScanned: LongInt;
  LiteralsWithUtf8: LongInt;
  Sequences: LongInt;
  Verbose: Boolean;

function IsUtf8Lead(B: Byte): Boolean;
begin
  IsUtf8Lead := (B >= $C2) and (B <= $F4);
end;

function IsUtf8Tail(B: Byte): Boolean;
begin
  IsUtf8Tail := (B >= $80) and (B <= $BF);
end;

{ ì¦ÞÉÔØ UTF-8 ÐÏÓÌ¦ÄÏ×ÎÏÓÔ¦ ×ÓÅÒÅÄÉÎ¦ ÏÄÎÏÇÏ ÒÑÄËÏ×ÏÇÏ Ì¦ÔÅÒÁÌÁ. }
function CountSequences(const Text: AnsiString; Start, Count: LongInt): LongInt;
var
  I, Found: LongInt;
begin
  Found := 0;
  I := Start;
  while (I < Start + Count - 1) and (I < Length(Text)) do
  begin
    if IsUtf8Lead(Byte(Text[I + 1])) and IsUtf8Tail(Byte(Text[I + 2])) then
    begin
      Inc(Found);
      Inc(I, 2);
    end
    else
      Inc(I);
  end;
  CountSequences := Found;
end;

procedure AuditFile(const Path: string);
var
  Text: AnsiString;
  L: TLexer;
  Token: TToken;
  Source: PChar;
  InFile, SequencesHere: LongInt;
begin
  try
    Text := '';
    with TFileStream.Create(Path, fmOpenRead or fmShareDenyNone) do
    try
      SetLength(Text, Size);
      if Size > 0 then
        ReadBuffer(Text[1], Size);
    finally
      Free;
    end;
  except
    WriteLn('SKIP: ÎÅ ÞÉÔÁ¤ÔØÓÑ ', Path);
    Exit;
  end;

  Inc(FilesScanned);
  if Text = '' then
    Exit;

  Source := PChar(Text);
  LexerInit(L, Source, Length(Text));
  InFile := 0;
  SequencesHere := 0;
  repeat
    Token := LexerNext(L);
    if (Token.Kind = tkString) and (Token.Length > 0) then
    begin
      SequencesHere := SequencesHere + CountSequences(Text, Token.Offset, Token.Length);
      if CountSequences(Text, Token.Offset, Token.Length) > 0 then
        Inc(InFile);
    end;
  until (Token.Kind = tkEof) or (Token.Kind = tkInvalid) or (L.Error <> leNone);

  if InFile > 0 then
  begin
    Inc(LiteralsWithUtf8, InFile);
    Inc(Sequences, SequencesHere);
    if Verbose then
      WriteLn(Format('  %-52s Ì¦ÔÅÒÁÌ¦× %d, ÐÏÓÌ¦ÄÏ×ÎÏÓÔÅÊ %d', [Path, InFile, SequencesHere]));
  end;
end;

procedure WalkDir(const Dir: string);
var
  SR: TSearchRec;
  Path: string;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then
        Continue;
      Path := IncludeTrailingPathDelimiter(Dir) + SR.Name;
      if (SR.Attr and faDirectory) <> 0 then
        WalkDir(Path)
      else if LowerCase(ExtractFileExt(SR.Name)) = '.pas' then
        AuditFile(Path);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

var
  I: LongInt;
begin
  Verbose := True;
  for I := 1 to ParamCount do
  begin
    if ParamStr(I) = '--quiet' then
      Verbose := False
    else if DirectoryExists(ParamStr(I)) then
      WalkDir(ExcludeTrailingPathDelimiter(ParamStr(I)))
    else
    begin
      WriteLn('ðïíéìëá: ÎÅÍÁ¤ ËÁÔÁÌÏÇÕ ', ParamStr(I));
      Halt(2);
    end;
  end;
  if ParamCount = 0 then
  begin
    WriteLn('÷ÉËÏÒÉÓÔÁÎÎÑ: kistochka-koi8u-literals [--quiet] ëáôáìïç [ëáôáìïç ...]');
    Halt(2);
  end;
  WriteLn(Format('KOI8U_LITERALS files=%d literals=%d sequences=%d',
    [FilesScanned, LiteralsWithUtf8, Sequences]));
end.
