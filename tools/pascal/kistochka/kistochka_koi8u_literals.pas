{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Аудит текстових л╕терал╕в у джерелах системи: ск╕льки з них несуть UTF-8.

  Вказ╕вка власника #2506: усередин╕ Вишн╕ текст - байти KOI8-U, а UTF-8
  лиша╓ться т╕льки на межах ╕з зовн╕шн╕ми форматами. Коментар╕ й документи
  це не стосу╓ться, тому раху╓мо не "рядки з кирилицею", а саме вм╕ст
  рядкових л╕терал╕в: ╖хн╕ байти потрапляють в образ ╕ в пор╕вняння з FPC.

  Лексер К╕сточки вже зна╓, де рядок, а де коментар чи апостроф у слов╕
  ("╕м'я"), тому чужий сканер тут не потр╕бен - це ╕ ╓ зв╕рка нашим же
  лексером.

  Друк: по одному рядку на файл ╕з ненульовим числом, пот╕м п╕дсумок
  `KOI8U_LITERALS files=N literals=M sequences=K`. Код виходу 0 завжди:
  це вим╕р, а не гейт. Гейт - `scripts/check-koi8u-literals.sh`. }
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

{ Л╕чить UTF-8 посл╕довност╕ всередин╕ одного рядкового л╕терала. }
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
    WriteLn('SKIP: '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' ', Path);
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
      WriteLn(Format('  %-52s '#$CC#$A6#$D4#$C5#$D2#$C1#$CC#$A6#$D7' %d, '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$CF#$D3#$D4#$C5#$CA' %d', [Path, InFile, SequencesHere]));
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
      WriteLn(#$F0#$EF#$ED#$E9#$EC#$EB#$E1': '#$CE#$C5#$CD#$C1#$A4' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5' ', ParamStr(I));
      Halt(2);
    end;
  end;
  if ParamCount = 0 then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': kistochka-koi8u-literals [--quiet] '#$EB#$E1#$F4#$E1#$EC#$EF#$E7' ['#$EB#$E1#$F4#$E1#$EC#$EF#$E7' ...]');
    Halt(2);
  end;
  WriteLn(Format('KOI8U_LITERALS files=%d literals=%d sequences=%d',
    [FilesScanned, LiteralsWithUtf8, Sequences]));
end.
