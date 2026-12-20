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
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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
  Stream: TFileStream;
  InFile, SequencesHere: LongInt;
begin
  if not FileExists(Path) then
  begin
    WriteLn('SKIP: файл не знайдено ', Path);
    Exit;
  end;

  Text := '';
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Text, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Text[1], Stream.Size);
  finally
    Stream.Free;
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
      WriteLn(Format('  %-52s л╕терал╕в %d, посл╕довностей %d', [Path, InFile, SequencesHere]));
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
      WriteLn('ПОМИЛКА: нема╓ каталогу ', ParamStr(I));
      Halt(2);
    end;
  end;
  if ParamCount = 0 then
  begin
    WriteLn('Використання: kistochka-koi8u-literals [--quiet] КАТАЛОГ [КАТАЛОГ ...]');
    Halt(2);
  end;
  WriteLn(Format('KOI8U_LITERALS files=%d literals=%d sequences=%d',
    [FilesScanned, LiteralsWithUtf8, Sequences]));
end.
