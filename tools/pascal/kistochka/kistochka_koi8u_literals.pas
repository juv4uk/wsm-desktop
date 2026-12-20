{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Аудит текстових літералів у джерелах системи: скільки з них несуть UTF-8.

  ÷казівка власника #2506: усередині ÷ишні текст - байти KOI8-U, а UTF-8
  лишається тільки на межах із зовнішніми форматами. Коментарі й документи
  це не стосується, тому рахуємо не "рядки з кирилицею", а саме вміст
  рядкових літералів: їхні байти потрапляють в образ і в порівняння з FPC.

  Лексер Кісточки вже знає, де рядок, а де коментар чи апостроф у слові
  ("ім'я"), тому чужий сканер тут не потрібен - це і є звірка нашим же
  лексером.

  Друк: по одному рядку на файл із ненульовим числом, потім підсумок
  `KOI8U_LITERALS files=N literals=M sequences=K`. Код виходу 0 завжди:
  це вимір, а не гейт. Гейт - `scripts/check-koi8u-literals.sh`. }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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

{ Лічить UTF-8 послідовності всередині одного рядкового літерала. }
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
      WriteLn(Format('  %-52s літералів %d, послідовностей %d', [Path, InFile, SequencesHere]));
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
      WriteLn('ПОМИЛКА: немає каталогу ', ParamStr(I));
      Halt(2);
    end;
  end;
  if ParamCount = 0 then
  begin
    WriteLn('÷икористання: kistochka-koi8u-literals [--quiet] КАТАЛОГ [КАТАЛОГ ...]');
    Halt(2);
  end;
  WriteLn(Format('KOI8U_LITERALS files=%d literals=%d sequences=%d',
    [FilesScanned, LiteralsWithUtf8, Sequences]));
end.
