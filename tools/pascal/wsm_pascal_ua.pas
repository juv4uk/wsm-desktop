{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Українська проєкція Pascal першого профілю ALGO v2.0.
  Це лексичний перетворювач перед Free Pascal, а не окремий компілятор.

  Працює з UTF-8 байтами, щоб мапа позицій відповідала байтовим діапазонам
  редактора й діагностики FPC. Рядки, коментарі, директиви та решта тексту
  копіюються без змін. Заміна виконується тільки для цілої лексеми.

  Кириличні ідентифікатори кодуються як wsmua_<hex UTF-8 lowercase>. Таблиця
  ідентифікаторів у відповіді дає точне оборотне відображення в написання
  першої появи; регістр не впливає на ідентичність Pascal-ідентифікатора.
  Для колізій із наявними ASCII-ідентифікаторами додається числовий суфікс.

  Джерело історичного словника: посібник «Мова програмування ALGO v.2.0»,
  розділ «Символи і зарезервовані слова», таблиця Pascal / ALGO. }

unit wsm_pascal_ua;

{$mode objfpc}{$H+}

interface

type
  { Усі зсуви — нульові, довжини — у байтах UTF-8. Для зміненого фрагмента
    кожен байт згенерованого фрагмента вказує на початок джерельного фрагмента. }
  TPositionMapEntry = record
    SourceStart: SizeInt;
    SourceLength: SizeInt;
    GeneratedStart: SizeInt;
    GeneratedLength: SizeInt;
    Identity: Boolean;
  end;
  TPositionMap = array of TPositionMapEntry;

  { Зберігаємо написання першої появи. Pascal не розрізняє регістр
    ідентифікаторів, тому всі наступні варіанти регістру мають той самий код. }
  TIdentifierMapEntry = record
    SourceIdentifier: RawByteString;
    CanonicalIdentifier: RawByteString;
    GeneratedIdentifier: RawByteString;
  end;
  TIdentifierMap = array of TIdentifierMapEntry;

{ Перетворює український профіль ALGO v2.0 на текст, який приймає FPC.
  Помилка повертає False, порожній/частковий результат не можна компілювати.
  Мапи позицій та ідентифікаторів належать одному конкретному виклику. }
function ProjectToFPC(const Source: RawByteString;
  out Generated: RawByteString; out PositionMap: TPositionMap;
  out IdentifierMap: TIdentifierMap; out ErrorText: string): Boolean;

{ Повертає джерельний ідентифікатор за згенерованим іменем із таблиці
  відповідного виклику ProjectToFPC. Зберігається написання першої появи. }
function DecodeIdentifier(const GeneratedIdentifier: RawByteString;
  const IdentifierMap: TIdentifierMap;
  out SourceIdentifier: RawByteString): Boolean;

{ Переклад позицій у нульових байтових зсувах. Для позиції всередині
  заміненого слова повертається початок відповідного слова/фрази.
  Для виходу за межі або порожньої мапи повертається -1. }
function GeneratedToSourceOffset(const PositionMap: TPositionMap;
  GeneratedOffset: SizeInt): SizeInt;
function SourceToGeneratedOffset(const PositionMap: TPositionMap;
  SourceOffset: SizeInt): SizeInt;

implementation

uses
  SysUtils, Classes;

const
  FpcMaximumIdentifierLength = 127;
  EncodedIdentifierPrefix = 'wsmua_';
  HexDigits = '0123456789abcdef';

  UkrainianKeywords: array[0..25] of RawByteString = (
    'та', 'масив', 'початок', 'випадок', 'константи', 'виконати',
    'інакше', 'кінець', 'для', 'функція', 'якщо', 'не', 'із', 'або',
    'процедура', 'програма', 'запис', 'повторювати', 'то', 'до',
    'типи', 'покине', 'змінні', 'поки', 'мітки', 'рядки'
  );

  FpcKeywords: array[0..25] of RawByteString = (
    'and', 'array', 'begin', 'case', 'const', 'do',
    'else', 'end', 'for', 'function', 'if', 'not', 'of', 'or',
    'procedure', 'program', 'record', 'repeat', 'then', 'to',
    'type', 'until', 'var', 'while', 'label', 'string'
  );

type
  TCommentKind = (ckBrace, ckParen);
  TCommentStack = array of TCommentKind;

function IsAsciiLetter(const C: AnsiChar): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or
            ((C >= 'a') and (C <= 'z'));
end;

function IsAsciiDigit(const C: AnsiChar): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsCyrillicIdentifierCodePoint(const CodePoint: LongWord): Boolean;
begin
  { ALGO v2.0 прямо дозволяє українські літери; приймаємо кириличний
    блок для назв із повного українського/кириличного алфавіту. }
  Result := (CodePoint >= $0400) and (CodePoint <= $052F) and
            (CodePoint <> $0488) and (CodePoint <> $0489);
end;

function DecodeUtf8At(const S: RawByteString; const Index: SizeInt;
  out CodePoint: LongWord; out ByteCount: SizeInt): Boolean;
var
  B1, B2, B3, B4: LongWord;
begin
  Result := False;
  CodePoint := 0;
  ByteCount := 0;
  if (Index < 1) or (Index > Length(S)) then
    Exit;

  B1 := Ord(S[Index]);
  if B1 < $80 then
  begin
    CodePoint := B1;
    ByteCount := 1;
    Exit(True);
  end;

  if (B1 >= $C2) and (B1 <= $DF) then
  begin
    if Index + 1 > Length(S) then
      Exit;
    B2 := Ord(S[Index + 1]);
    if (B2 and $C0) <> $80 then
      Exit;
    CodePoint := ((B1 and $1F) shl 6) or (B2 and $3F);
    ByteCount := 2;
    Exit(True);
  end;

  if (B1 >= $E0) and (B1 <= $EF) then
  begin
    if Index + 2 > Length(S) then
      Exit;
    B2 := Ord(S[Index + 1]);
    B3 := Ord(S[Index + 2]);
    if ((B2 and $C0) <> $80) or ((B3 and $C0) <> $80) then
      Exit;
    if (B1 = $E0) and (B2 < $A0) then
      Exit;
    if (B1 = $ED) and (B2 >= $A0) then
      Exit;
    CodePoint := ((B1 and $0F) shl 12) or
                 ((B2 and $3F) shl 6) or (B3 and $3F);
    ByteCount := 3;
    Exit(True);
  end;

  if (B1 >= $F0) and (B1 <= $F4) then
  begin
    if Index + 3 > Length(S) then
      Exit;
    B2 := Ord(S[Index + 1]);
    B3 := Ord(S[Index + 2]);
    B4 := Ord(S[Index + 3]);
    if ((B2 and $C0) <> $80) or ((B3 and $C0) <> $80) or
       ((B4 and $C0) <> $80) then
      Exit;
    if (B1 = $F0) and (B2 < $90) then
      Exit;
    if (B1 = $F4) and (B2 > $8F) then
      Exit;
    CodePoint := ((B1 and $07) shl 18) or
                 ((B2 and $3F) shl 12) or
                 ((B3 and $3F) shl 6) or (B4 and $3F);
    if CodePoint > $10FFFF then
      Exit;
    ByteCount := 4;
    Exit(True);
  end;
end;

function EncodeUtf8(const CodePoint: LongWord): RawByteString;
begin
  Result := '';
  if CodePoint <= $7F then
    Result := Chr(CodePoint)
  else if CodePoint <= $7FF then
    Result := Chr($C0 or (CodePoint shr 6)) +
              Chr($80 or (CodePoint and $3F))
  else if CodePoint <= $FFFF then
    Result := Chr($E0 or (CodePoint shr 12)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F))
  else
    Result := Chr($F0 or (CodePoint shr 18)) +
              Chr($80 or ((CodePoint shr 12) and $3F)) +
              Chr($80 or ((CodePoint shr 6) and $3F)) +
              Chr($80 or (CodePoint and $3F));
end;

function LowerCodePoint(const CodePoint: LongWord): LongWord;
begin
  Result := CodePoint;
  if (CodePoint >= Ord('A')) and (CodePoint <= Ord('Z')) then
    Exit(CodePoint + 32);

  { Кирилиця: основні та українські літери, включно з Ґ/ґ, Є/є, І/і, Ї/ї. }
  if (CodePoint >= $0400) and (CodePoint <= $040F) then
    Exit(CodePoint + $50);
  if (CodePoint >= $0410) and (CodePoint <= $042F) then
    Exit(CodePoint + $20);
  if (CodePoint = $0490) then
    Exit($0491);
  if (CodePoint = $04C0) then
    Exit($04CF);

  { У розширеннях кирилиці більшість пар має парний верхній код. }
  if ((CodePoint >= $0460) and (CodePoint <= $0481) and
      ((CodePoint and 1) = 0)) or
     ((CodePoint >= $048A) and (CodePoint <= $04BF) and
      ((CodePoint and 1) = 0)) or
     ((CodePoint >= $04D0) and (CodePoint <= $052E) and
      ((CodePoint and 1) = 0)) then
    Exit(CodePoint + 1);
end;

function LowerUtf8(const S: RawByteString): RawByteString;
var
  I, Count: SizeInt;
  CodePoint: LongWord;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if not DecodeUtf8At(S, I, CodePoint, Count) then
    begin
      Result := Result + S[I];
      Inc(I);
    end
    else
    begin
      Result := Result + EncodeUtf8(LowerCodePoint(CodePoint));
      Inc(I, Count);
    end;
  end;
end;

function LowerAscii(const S: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := AnsiChar(Ord(Result[I]) + 32);
end;

function IsIdentifierStartAt(const S: RawByteString; const Index: SizeInt): Boolean;
var
  CodePoint: LongWord;
  Count: SizeInt;
begin
  Result := False;
  if not DecodeUtf8At(S, Index, CodePoint, Count) then
    Exit;
  Result := (CodePoint = Ord('_')) or
            ((CodePoint < $80) and IsAsciiLetter(AnsiChar(CodePoint))) or
            IsCyrillicIdentifierCodePoint(CodePoint);
end;

function IsIdentifierContinueAt(const S: RawByteString; const Index: SizeInt): Boolean;
var
  CodePoint: LongWord;
  Count: SizeInt;
begin
  Result := False;
  if not DecodeUtf8At(S, Index, CodePoint, Count) then
    Exit;
  Result := IsIdentifierStartAt(S, Index) or
            ((CodePoint < $80) and IsAsciiDigit(AnsiChar(CodePoint)));
end;

function ReadIdentifier(const S: RawByteString; const StartIndex: SizeInt;
  out EndIndex: SizeInt; out HasCyrillic: Boolean;
  out ErrorText: string): Boolean;
var
  I, Count: SizeInt;
  CodePoint: LongWord;
begin
  Result := False;
  EndIndex := StartIndex;
  HasCyrillic := False;
  if not DecodeUtf8At(S, StartIndex, CodePoint, Count) then
  begin
    ErrorText := Format('некоректний UTF-8 біля байта %d', [StartIndex - 1]);
    Exit;
  end;
  if not IsIdentifierStartAt(S, StartIndex) then
    Exit;

  I := StartIndex;
  while I <= Length(S) do
  begin
    if not DecodeUtf8At(S, I, CodePoint, Count) then
    begin
      ErrorText := Format('некоректний UTF-8 біля байта %d', [I - 1]);
      Exit;
    end;
    if not IsIdentifierContinueAt(S, I) then
      Break;
    if IsCyrillicIdentifierCodePoint(CodePoint) then
      HasCyrillic := True;
    Inc(I, Count);
  end;

  EndIndex := I;
  Result := True;
end;

function IsWhitespace(const C: AnsiChar): Boolean;
begin
  Result := C in [#9, #10, #11, #12, #13, ' '];
end;

function SkipQuotedString(const S: RawByteString; const StartIndex: SizeInt;
  out EndIndex: SizeInt): Boolean;
var
  I: SizeInt;
begin
  I := StartIndex + 1;
  while I <= Length(S) do
  begin
    if S[I] = '''' then
    begin
      if (I < Length(S)) and (S[I + 1] = '''') then
        Inc(I, 2)
      else
      begin
        EndIndex := I + 1;
        Exit(True);
      end;
    end
    else
      Inc(I);
  end;
  EndIndex := Length(S) + 1;
  Result := False;
end;

function SkipBlockComment(const S: RawByteString; const StartIndex: SizeInt;
  out EndIndex: SizeInt): Boolean;
var
  I: SizeInt;
  Stack: TCommentStack;
  Kind: TCommentKind;
begin
  SetLength(Stack, 1);
  if S[StartIndex] = '{' then
  begin
    Stack[0] := ckBrace;
    I := StartIndex + 1;
  end
  else
  begin
    Stack[0] := ckParen;
    I := StartIndex + 2;
  end;

  while (I <= Length(S)) and (Length(Stack) > 0) do
  begin
    if S[I] = '{' then
    begin
      SetLength(Stack, Length(Stack) + 1);
      Stack[High(Stack)] := ckBrace;
      Inc(I);
      Continue;
    end;

    if (S[I] = '(') and (I < Length(S)) and (S[I + 1] = '*') then
    begin
      SetLength(Stack, Length(Stack) + 1);
      Stack[High(Stack)] := ckParen;
      Inc(I, 2);
      Continue;
    end;

    Kind := Stack[High(Stack)];
    if (Kind = ckBrace) and (S[I] = '}') then
    begin
      SetLength(Stack, Length(Stack) - 1);
      Inc(I);
      Continue;
    end;

    if (Kind = ckParen) and (S[I] = '*') and
       (I < Length(S)) and (S[I + 1] = ')') then
    begin
      SetLength(Stack, Length(Stack) - 1);
      Inc(I, 2);
      Continue;
    end;

    Inc(I);
  end;

  EndIndex := I;
  Result := Length(Stack) = 0;
end;

function FindIdentifier(const IdentifierMap: TIdentifierMap;
  const CanonicalIdentifier: RawByteString): SizeInt;
var
  I: SizeInt;
begin
  Result := -1;
  for I := 0 to High(IdentifierMap) do
    if IdentifierMap[I].CanonicalIdentifier = CanonicalIdentifier then
      Exit(I);
end;

function FindGeneratedIdentifier(const IdentifierMap: TIdentifierMap;
  const GeneratedIdentifier: RawByteString): SizeInt;
var
  I: SizeInt;
begin
  Result := -1;
  for I := 0 to High(IdentifierMap) do
    if LowerAscii(IdentifierMap[I].GeneratedIdentifier) =
       LowerAscii(GeneratedIdentifier) then
      Exit(I);
end;

procedure AddIdentifier(var IdentifierMap: TIdentifierMap;
  const SourceIdentifier: RawByteString);
var
  Canonical: RawByteString;
  N: SizeInt;
begin
  Canonical := LowerUtf8(SourceIdentifier);
  if FindIdentifier(IdentifierMap, Canonical) >= 0 then
    Exit;
  N := Length(IdentifierMap);
  SetLength(IdentifierMap, N + 1);
  IdentifierMap[N].SourceIdentifier := SourceIdentifier;
  IdentifierMap[N].CanonicalIdentifier := Canonical;
  IdentifierMap[N].GeneratedIdentifier := '';
end;

function AppendSegment(const Source: RawByteString;
  var Generated: RawByteString; var PositionMap: TPositionMap;
  const SourceStart, SourceLength: SizeInt;
  const Replacement: RawByteString; const Identity: Boolean): Boolean;
var
  N, GeneratedStart: SizeInt;
begin
  Result := True;
  if SourceLength <= 0 then
    Exit;

  GeneratedStart := Length(Generated);
  Generated := Generated + Replacement;

  if Identity and (SourceLength = Length(Replacement)) and
     (Length(PositionMap) > 0) and
     PositionMap[High(PositionMap)].Identity and
     (PositionMap[High(PositionMap)].SourceStart +
      PositionMap[High(PositionMap)].SourceLength = SourceStart) and
     (PositionMap[High(PositionMap)].GeneratedStart +
      PositionMap[High(PositionMap)].GeneratedLength = GeneratedStart) then
  begin
    Inc(PositionMap[High(PositionMap)].SourceLength, SourceLength);
    Inc(PositionMap[High(PositionMap)].GeneratedLength, Length(Replacement));
    Exit;
  end;

  N := Length(PositionMap);
  SetLength(PositionMap, N + 1);
  PositionMap[N].SourceStart := SourceStart;
  PositionMap[N].SourceLength := SourceLength;
  PositionMap[N].GeneratedStart := GeneratedStart;
  PositionMap[N].GeneratedLength := Length(Replacement);
  PositionMap[N].Identity := Identity and
    (SourceLength = Length(Replacement));
end;

function AppendUnchanged(const Source: RawByteString;
  var Generated: RawByteString; var PositionMap: TPositionMap;
  const StartIndex, EndIndex: SizeInt): Boolean;
var
  Piece: RawByteString;
begin
  if EndIndex <= StartIndex then
    Exit(True);
  Piece := Copy(Source, StartIndex, EndIndex - StartIndex);
  Result := AppendSegment(Source, Generated, PositionMap,
    StartIndex - 1, EndIndex - StartIndex, Piece, True);
end;

function AppendReplacement(var Generated: RawByteString;
  var PositionMap: TPositionMap;
  const SourceStart, SourceLength: SizeInt;
  const Replacement: RawByteString): Boolean;
var
  N, GeneratedStart: SizeInt;
begin
  Result := True;
  GeneratedStart := Length(Generated);
  Generated := Generated + Replacement;
  N := Length(PositionMap);
  SetLength(PositionMap, N + 1);
  PositionMap[N].SourceStart := SourceStart;
  PositionMap[N].SourceLength := SourceLength;
  PositionMap[N].GeneratedStart := GeneratedStart;
  PositionMap[N].GeneratedLength := Length(Replacement);
  PositionMap[N].Identity := False;
end;

function CollectIdentifiers(const Source: RawByteString;
  var UsedAscii: TStringList; var IdentifierMap: TIdentifierMap;
  out ErrorText: string): Boolean;
var
  I, EndIndex, Count: SizeInt;
  Token: RawByteString;
  HasCyrillic: Boolean;
  CodePoint: LongWord;
begin
  Result := False;
  ErrorText := '';
  I := 1;
  while I <= Length(Source) do
  begin
    if Source[I] = '''' then
    begin
      if not SkipQuotedString(Source, I, EndIndex) then
      begin
        ErrorText := Format('незакритий рядковий літерал біля байта %d', [I - 1]);
        Exit;
      end;
      I := EndIndex;
      Continue;
    end;

    if (Source[I] = '/') and (I < Length(Source)) and
       (Source[I + 1] = '/') then
    begin
      I := I + 2;
      while (I <= Length(Source)) and (Source[I] <> #10) do
        Inc(I);
      Continue;
    end;

    if (Source[I] = '{') or
       ((Source[I] = '(') and (I < Length(Source)) and (Source[I + 1] = '*')) then
    begin
      if not SkipBlockComment(Source, I, EndIndex) then
      begin
        ErrorText := Format('незакритий коментар біля байта %d', [I - 1]);
        Exit;
      end;
      I := EndIndex;
      Continue;
    end;

    if IsIdentifierStartAt(Source, I) then
    begin
      if not ReadIdentifier(Source, I, EndIndex, HasCyrillic, ErrorText) then
        Exit;
      Token := Copy(Source, I, EndIndex - I);
      if HasCyrillic then
        AddIdentifier(IdentifierMap, Token)
      else
        UsedAscii.Add(LowerAscii(Token));
      I := EndIndex;
      Continue;
    end;

    if Ord(Source[I]) >= $80 then
    begin
      if not DecodeUtf8At(Source, I, CodePoint, Count) then
        ErrorText := Format('некоректний UTF-8 біля байта %d', [I - 1])
      else
        ErrorText := Format(
          'поза рядком/коментарем дозволені лише кириличні Unicode-літери; байт %d',
          [I - 1]);
      Exit;
    end;

    Inc(I);
  end;

  Result := True;
end;

function BuildIdentifierNames(var IdentifierMap: TIdentifierMap;
  var UsedAscii: TStringList; out ErrorText: string): Boolean;
var
  I, Suffix: SizeInt;
  Candidate, BaseName: RawByteString;
  B: Byte;
begin
  Result := False;
  ErrorText := '';

  for I := 0 to High(IdentifierMap) do
  begin
    BaseName := EncodedIdentifierPrefix;
    for Suffix := 1 to Length(IdentifierMap[I].CanonicalIdentifier) do
    begin
      B := Ord(IdentifierMap[I].CanonicalIdentifier[Suffix]);
      BaseName := BaseName + HexDigits[(B shr 4) + 1] +
                  HexDigits[(B and $0F) + 1];
    end;

    if Length(BaseName) > FpcMaximumIdentifierLength then
    begin
      ErrorText := 'ідентифікатор "' + IdentifierMap[I].SourceIdentifier +
        '" завеликий після кодування: ' + IntToStr(Length(BaseName)) +
        ' байтів, межа FPC — ' + IntToStr(FpcMaximumIdentifierLength);
      Exit;
    end;

    Candidate := BaseName;
    Suffix := 1;
    while UsedAscii.IndexOf(Candidate) >= 0 do
    begin
      Candidate := BaseName + '_' + IntToStr(Suffix);
      Inc(Suffix);
      if Length(Candidate) > FpcMaximumIdentifierLength then
      begin
        ErrorText := 'неможливо безпечно закодувати ідентифікатор "' +
          IdentifierMap[I].SourceIdentifier + '": перевищено межу FPC';
        Exit;
      end;
    end;

    IdentifierMap[I].GeneratedIdentifier := Candidate;
    UsedAscii.Add(Candidate);
  end;

  Result := True;
end;

function FindKeyword(const LowerIdentifier: RawByteString): SizeInt;
var
  I: SizeInt;
begin
  Result := -1;
  for I := Low(UkrainianKeywords) to High(UkrainianKeywords) do
    if LowerIdentifier = UkrainianKeywords[I] then
      Exit(I);
end;

function TryPhrase(const Source: RawByteString; const FirstEnd: SizeInt;
  const SecondWord: RawByteString; out PhraseEnd: SizeInt;
  out ErrorText: string): Boolean;
var
  I, WordEnd: SizeInt;
  HasCyrillic: Boolean;
  Token: RawByteString;
begin
  Result := False;
  PhraseEnd := FirstEnd;
  I := FirstEnd;
  while (I <= Length(Source)) and IsWhitespace(Source[I]) do
    Inc(I);
  if (I > Length(Source)) or not IsIdentifierStartAt(Source, I) then
    Exit;

  if not ReadIdentifier(Source, I, WordEnd, HasCyrillic, ErrorText) then
    Exit;
  Token := LowerUtf8(Copy(Source, I, WordEnd - I));
  if Token <> SecondWord then
    Exit;

  PhraseEnd := WordEnd;
  Result := True;
end;

function ProjectToFPC(const Source: RawByteString;
  out Generated: RawByteString; out PositionMap: TPositionMap;
  out IdentifierMap: TIdentifierMap; out ErrorText: string): Boolean;
var
  UsedAscii: TStringList;
  I, EndIndex, PhraseEnd, KeywordIndex, IdentifierIndex: SizeInt;
  Token, LowerToken, Replacement: RawByteString;
  HasCyrillic: Boolean;
  CodePoint: LongWord;
  Count: SizeInt;
begin
  Generated := '';
  PositionMap := nil;
  IdentifierMap := nil;
  ErrorText := '';
  UsedAscii := TStringList.Create;
  try
    UsedAscii.Sorted := True;
    UsedAscii.CaseSensitive := False;
    UsedAscii.Duplicates := dupIgnore;

    if not CollectIdentifiers(Source, UsedAscii, IdentifierMap, ErrorText) then
      Exit(False);
    if not BuildIdentifierNames(IdentifierMap, UsedAscii, ErrorText) then
      Exit(False);

    I := 1;
    while I <= Length(Source) do
    begin
      if Source[I] = '''' then
      begin
        if not SkipQuotedString(Source, I, EndIndex) then
        begin
          ErrorText := Format('незакритий рядковий літерал біля байта %d', [I - 1]);
          Exit(False);
        end;
        AppendUnchanged(Source, Generated, PositionMap, I, EndIndex);
        I := EndIndex;
        Continue;
      end;

      if (Source[I] = '/') and (I < Length(Source)) and
         (Source[I + 1] = '/') then
      begin
        EndIndex := I + 2;
        while (EndIndex <= Length(Source)) and (Source[EndIndex] <> #10) do
          Inc(EndIndex);
        AppendUnchanged(Source, Generated, PositionMap, I, EndIndex);
        I := EndIndex;
        Continue;
      end;

      if (Source[I] = '{') or
         ((Source[I] = '(') and (I < Length(Source)) and (Source[I + 1] = '*')) then
      begin
        if not SkipBlockComment(Source, I, EndIndex) then
        begin
          ErrorText := Format('незакритий коментар біля байта %d', [I - 1]);
          Exit(False);
        end;
        AppendUnchanged(Source, Generated, PositionMap, I, EndIndex);
        I := EndIndex;
        Continue;
      end;

      if IsIdentifierStartAt(Source, I) then
      begin
        if not ReadIdentifier(Source, I, EndIndex, HasCyrillic, ErrorText) then
          Exit(False);
        Token := Copy(Source, I, EndIndex - I);
        LowerToken := LowerUtf8(Token);

        { ALGO-фрази мають пріоритет над окремим словом «до». }
        if (LowerToken = 'вниз') or (LowerToken = 'йти') then
        begin
          if TryPhrase(Source, EndIndex, 'до', PhraseEnd, ErrorText) then
          begin
            if LowerToken = 'вниз' then
              Replacement := 'downto'
            else
              Replacement := 'goto';
            AppendReplacement(Generated, PositionMap, I - 1,
              PhraseEnd - I, Replacement);
            I := PhraseEnd;
            Continue;
          end;
          if ErrorText <> '' then
            Exit(False);
        end;

        KeywordIndex := FindKeyword(LowerToken);
        if KeywordIndex >= 0 then
        begin
          AppendReplacement(Generated, PositionMap, I - 1,
            EndIndex - I, FpcKeywords[KeywordIndex]);
        end
        else if HasCyrillic then
        begin
          IdentifierIndex := FindIdentifier(IdentifierMap, LowerToken);
          if IdentifierIndex < 0 then
          begin
            ErrorText := 'внутрішня помилка таблиці кириличних ідентифікаторів';
            Exit(False);
          end;
          AppendReplacement(Generated, PositionMap, I - 1,
            EndIndex - I, IdentifierMap[IdentifierIndex].GeneratedIdentifier);
        end
        else
          AppendUnchanged(Source, Generated, PositionMap, I, EndIndex);

        I := EndIndex;
        Continue;
      end;

      if Ord(Source[I]) >= $80 then
      begin
        if not DecodeUtf8At(Source, I, CodePoint, Count) then
          ErrorText := Format('некоректний UTF-8 біля байта %d', [I - 1])
        else
          ErrorText := Format(
            'поза рядком/коментарем дозволені лише кириличні Unicode-літери; байт %d',
            [I - 1]);
        Exit(False);
      end;

      AppendUnchanged(Source, Generated, PositionMap, I, I + 1);
      Inc(I);
    end;

    Result := True;
  finally
    UsedAscii.Free;
  end;
end;

function DecodeIdentifier(const GeneratedIdentifier: RawByteString;
  const IdentifierMap: TIdentifierMap;
  out SourceIdentifier: RawByteString): Boolean;
var
  I: SizeInt;
begin
  SourceIdentifier := '';
  I := FindGeneratedIdentifier(IdentifierMap, GeneratedIdentifier);
  Result := I >= 0;
  if Result then
    SourceIdentifier := IdentifierMap[I].SourceIdentifier;
end;

function GeneratedToSourceOffset(const PositionMap: TPositionMap;
  GeneratedOffset: SizeInt): SizeInt;
var
  I: SizeInt;
  Entry: TPositionMapEntry;
begin
  Result := -1;
  if Length(PositionMap) = 0 then
    Exit;
  for I := 0 to High(PositionMap) do
  begin
    Entry := PositionMap[I];
    if (GeneratedOffset >= Entry.GeneratedStart) and
       (GeneratedOffset < Entry.GeneratedStart + Entry.GeneratedLength) then
    begin
      if Entry.Identity then
        Exit(Entry.SourceStart + GeneratedOffset - Entry.GeneratedStart)
      else
        Exit(Entry.SourceStart);
    end;
  end;
  Entry := PositionMap[High(PositionMap)];
  if GeneratedOffset = Entry.GeneratedStart + Entry.GeneratedLength then
    Result := Entry.SourceStart + Entry.SourceLength;
end;

function SourceToGeneratedOffset(const PositionMap: TPositionMap;
  SourceOffset: SizeInt): SizeInt;
var
  I: SizeInt;
  Entry: TPositionMapEntry;
begin
  Result := -1;
  if Length(PositionMap) = 0 then
    Exit;
  for I := 0 to High(PositionMap) do
  begin
    Entry := PositionMap[I];
    if (SourceOffset >= Entry.SourceStart) and
       (SourceOffset < Entry.SourceStart + Entry.SourceLength) then
    begin
      if Entry.Identity then
        Exit(Entry.GeneratedStart + SourceOffset - Entry.SourceStart)
      else
        Exit(Entry.GeneratedStart);
    end;
  end;
  Entry := PositionMap[High(PositionMap)];
  if SourceOffset = Entry.SourceStart + Entry.SourceLength then
    Result := Entry.GeneratedStart + Entry.GeneratedLength;
end;

end.
