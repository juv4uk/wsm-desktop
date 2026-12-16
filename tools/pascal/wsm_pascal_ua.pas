{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Українська проєкція Pascal → Free Pascal.
  FPC лишається єдиним компілятором і джерелом семантики. Цей модуль змінює
  тільки лексичне написання ключових слів та ідентифікаторів. }
unit wsm_pascal_ua;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

type
  TPascalUASourceMapEntry = record
    SourceOffset: SizeInt;  { 0-based byte offset in the Ukrainian source }
    SourceLength: SizeInt;
    OutputOffset: SizeInt;  { 0-based byte offset in the FPC projection }
    OutputLength: SizeInt;
    Transformed: Boolean;
  end;

  TPascalUASourceMap = array of TPascalUASourceMapEntry;

function TranslatePascalUA(const Source: RawByteString;
  out OutputText: RawByteString; out SourceMap: TPascalUASourceMap;
  out ErrorMessage: RawByteString): Boolean;

function MapPascalUASourceOffsetToOutput(const SourceMap: TPascalUASourceMap;
  const SourceOffset: SizeInt; out OutputOffset: SizeInt): Boolean;

function MapPascalUAOutputOffsetToSource(const SourceMap: TPascalUASourceMap;
  const OutputOffset: SizeInt; out SourceOffset: SizeInt): Boolean;

implementation

uses
  SysUtils;

const
  MaxSourceBytes = 16 * 1024 * 1024;
  MaxOutputBytes = 32 * 1024 * 1024;
  MaxFPCIdentifierBytes = 127;
  ManglingPrefix = 'wsmua_';
  HexDigits = '0123456789abcdef';

type
  TKeywordPair = record
    Ukrainian: RawByteString;
    FPC: RawByteString;
  end;

const
  { ALGO v2.0: задокументовані українські відповідники зарезервованих слів.
    Двослівні форми обробляються окремо в TryPhrase. }
  Keywords: array[0..27] of TKeywordPair = (
    (Ukrainian: 'та';          FPC: 'and'),
    (Ukrainian: 'масив';       FPC: 'array'),
    (Ukrainian: 'початок';     FPC: 'begin'),
    (Ukrainian: 'випадок';     FPC: 'case'),
    (Ukrainian: 'константи';   FPC: 'const'),
    (Ukrainian: 'виконати';    FPC: 'do'),
    (Ukrainian: 'інакше';      FPC: 'else'),
    (Ukrainian: 'кінець';      FPC: 'end'),
    (Ukrainian: 'для';         FPC: 'for'),
    (Ukrainian: 'функція';     FPC: 'function'),
    (Ukrainian: 'якщо';        FPC: 'if'),
    (Ukrainian: 'не';          FPC: 'not'),
    (Ukrainian: 'із';          FPC: 'of'),
    (Ukrainian: 'або';         FPC: 'or'),
    (Ukrainian: 'процедура';   FPC: 'procedure'),
    (Ukrainian: 'програма';    FPC: 'program'),
    (Ukrainian: 'запис';       FPC: 'record'),
    (Ukrainian: 'повторювати'; FPC: 'repeat'),
    (Ukrainian: 'то';          FPC: 'then'),
    (Ukrainian: 'до';          FPC: 'to'),
    (Ukrainian: 'типи';        FPC: 'type'),
    (Ukrainian: 'покине';      FPC: 'until'),
    (Ukrainian: 'змінні';      FPC: 'var'),
    (Ukrainian: 'поки';        FPC: 'while'),
    (Ukrainian: 'мітки';       FPC: 'label'),
    (Ukrainian: 'рядки';       FPC: 'string'),
    (Ukrainian: 'div';         FPC: 'div'),
    (Ukrainian: 'mod';         FPC: 'mod')
  );

function IsSpaceByte(const C: Char): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function IsAsciiLetter(const C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or
            ((C >= 'A') and (C <= 'Z'));
end;

function IsIdentifierByte(const S: RawByteString; const P: SizeInt;
  const First: Boolean): Boolean;
var
  B: Byte;
begin
  if (P < 1) or (P > Length(S)) then
    Exit(False);
  B := Ord(S[P]);
  if B >= $80 then
    Exit(True);
  if IsAsciiLetter(S[P]) or (S[P] = '_') then
    Exit(True);
  Result := (not First) and (S[P] >= '0') and (S[P] <= '9');
end;

function ScanIdentifierEnd(const S: RawByteString;
  const StartAt: SizeInt): SizeInt;
begin
  Result := StartAt;
  if not IsIdentifierByte(S, Result, True) then
    Exit;
  Inc(Result);
  while IsIdentifierByte(S, Result, False) do
    Inc(Result);
end;

function IsContinuation(const B: Byte): Boolean;
begin
  Result := (B >= $80) and (B <= $BF);
end;

function ValidUtf8(const S: RawByteString; out BadAt: SizeInt): Boolean;
var
  I, N: SizeInt;
  B1, B2, B3, B4: Byte;
begin
  Result := False;
  BadAt := 0;
  I := 1;
  while I <= Length(S) do
  begin
    B1 := Ord(S[I]);
    if B1 <= $7F then
    begin
      if B1 = 0 then
      begin
        BadAt := I;
        Exit;
      end;
      Inc(I);
      Continue;
    end;

    N := 0;
    if (B1 >= $C2) and (B1 <= $DF) then
      N := 2
    else if (B1 >= $E0) and (B1 <= $EF) then
      N := 3
    else if (B1 >= $F0) and (B1 <= $F4) then
      N := 4
    else
    begin
      BadAt := I;
      Exit;
    end;

    if I + N - 1 > Length(S) then
    begin
      BadAt := I;
      Exit;
    end;

    B2 := Ord(S[I + 1]);
    if not IsContinuation(B2) then
    begin
      BadAt := I + 1;
      Exit;
    end;

    if (B1 = $E0) and (B2 < $A0) then
    begin
      BadAt := I;
      Exit;
    end;
    if (B1 = $ED) and (B2 >= $A0) then
    begin
      BadAt := I;
      Exit;
    end;
    if (B1 = $F0) and (B2 < $90) then
    begin
      BadAt := I;
      Exit;
    end;
    if (B1 = $F4) and (B2 > $8F) then
    begin
      BadAt := I;
      Exit;
    end;

    if N >= 3 then
    begin
      B3 := Ord(S[I + 2]);
      if not IsContinuation(B3) then
      begin
        BadAt := I + 2;
        Exit;
      end;
    end;
    if N = 4 then
    begin
      B4 := Ord(S[I + 3]);
      if not IsContinuation(B4) then
      begin
        BadAt := I + 3;
        Exit;
      end;
    end;
    Inc(I, N);
  end;
  Result := True;
end;

function FoldUkrainian(const S: RawByteString): RawByteString;
var
  I: SizeInt;
  B1, B2: Byte;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    B1 := Ord(S[I]);
    if B1 < $80 then
    begin
      if (S[I] >= 'A') and (S[I] <= 'Z') then
        Result := Result + AnsiChar(B1 + 32)
      else
        Result := Result + S[I];
      Inc(I);
      Continue;
    end;

    if I < Length(S) then
    begin
      B2 := Ord(S[I + 1]);
      if (B1 = $D0) and (B2 >= $90) and (B2 <= $9F) then
      begin
        Result := Result + AnsiChar($D0) + AnsiChar(B2 + $20);
        Inc(I, 2);
        Continue;
      end;
      if (B1 = $D0) and (B2 >= $A0) and (B2 <= $AF) then
      begin
        Result := Result + AnsiChar($D1) + AnsiChar(B2 - $20);
        Inc(I, 2);
        Continue;
      end;
      if (B1 = $D0) and ((B2 = $81) or (B2 = $84) or
         (B2 = $86) or (B2 = $87)) then
      begin
        Result := Result + AnsiChar($D1) + AnsiChar(B2 + $10);
        Inc(I, 2);
        Continue;
      end;
      if (B1 = $D2) and (B2 = $90) then
      begin
        Result := Result + AnsiChar($D2) + AnsiChar($91);
        Inc(I, 2);
        Continue;
      end;
    end;

    Result := Result + S[I];
    Inc(I);
  end;
end;

function HasNonAscii(const S: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  for I := 1 to Length(S) do
    if Ord(S[I]) >= $80 then
      Exit(True);
end;

function HexEncode(const S: RawByteString): RawByteString;
var
  I: SizeInt;
  B: Byte;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    B := Ord(S[I]);
    Result := Result + HexDigits[(B shr 4) + 1] + HexDigits[(B and $0F) + 1];
  end;
end;

function MangleIdentifier(const Identifier: RawByteString;
  out Mangled: RawByteString): Boolean;
var
  Folded: RawByteString;
  Prefix: RawByteString;
begin
  Folded := FoldUkrainian(Identifier);
  if HasNonAscii(Folded) then
    Prefix := 'wsmua_u_'
  else
    Prefix := 'wsmua_a_';
  Mangled := Prefix + HexEncode(Folded);
  Result := Length(Mangled) <= MaxFPCIdentifierBytes;
end;

function KeywordTarget(const Word: RawByteString): RawByteString;
var
  I: SizeInt;
begin
  Result := '';
  for I := Low(Keywords) to High(Keywords) do
    if Word = Keywords[I].Ukrainian then
      Exit(Keywords[I].FPC);
end;

procedure SetFailure(const Source: RawByteString; const Position: SizeInt;
  const MessageText: RawByteString; out ErrorMessage: RawByteString);
var
  I, LineNo, ColumnNo, StopAt: SizeInt;
begin
  LineNo := 1;
  ColumnNo := 1;
  StopAt := Position - 1;
  if StopAt > Length(Source) then
    StopAt := Length(Source);
  I := 1;
  while I <= StopAt do
  begin
    if Source[I] = #13 then
    begin
      Inc(LineNo);
      ColumnNo := 1;
      if (I < StopAt) and (Source[I + 1] = #10) then
        Inc(I);
    end
    else if Source[I] = #10 then
    begin
      Inc(LineNo);
      ColumnNo := 1;
    end
    else
      Inc(ColumnNo);
    Inc(I);
  end;
  ErrorMessage := 'рядок ' + IntToStr(LineNo) + ', байтовий стовпець ' +
    IntToStr(ColumnNo) + ': ' + MessageText;
end;

function OutputWithinLimit(const Source: RawByteString;
  const Position: SizeInt; const OutputText: RawByteString;
  out ErrorMessage: RawByteString): Boolean;
begin
  Result := Length(OutputText) <= MaxOutputBytes;
  if not Result then
    SetFailure(Source, Position, 'результат перевищує 32 MiB', ErrorMessage);
end;

procedure AddMapEntry(var SourceMap: TPascalUASourceMap;
  const SourceOffset, SourceLength, OutputOffset, OutputLength: SizeInt;
  const Transformed: Boolean);
var
  N: SizeInt;
begin
  if SourceLength <= 0 then
    Exit;
  N := Length(SourceMap);
  SetLength(SourceMap, N + 1);
  SourceMap[N].SourceOffset := SourceOffset;
  SourceMap[N].SourceLength := SourceLength;
  SourceMap[N].OutputOffset := OutputOffset;
  SourceMap[N].OutputLength := OutputLength;
  SourceMap[N].Transformed := Transformed;
end;

procedure AppendMapped(const Source: RawByteString; const StartAt, Count: SizeInt;
  var OutputText: RawByteString; var SourceMap: TPascalUASourceMap);
var
  OutputAt: SizeInt;
begin
  if Count <= 0 then
    Exit;
  OutputAt := Length(OutputText);
  OutputText := OutputText + Copy(Source, StartAt, Count);
  AddMapEntry(SourceMap, StartAt - 1, Count, OutputAt, Count, False);
end;

procedure AppendReplacement(const StartAt, Count: SizeInt;
  const Replacement: RawByteString; var OutputText: RawByteString;
  var SourceMap: TPascalUASourceMap);
var
  OutputAt: SizeInt;
begin
  OutputAt := Length(OutputText);
  OutputText := OutputText + Replacement;
  AddMapEntry(SourceMap, StartAt - 1, Count, OutputAt,
    Length(Replacement), True);
end;

function TryTwoWordPhrase(const Source, FirstWord: RawByteString;
  const FirstEnd: SizeInt; out PhraseEnd: SizeInt;
  out Replacement: RawByteString): Boolean;
var
  P, SecondEnd: SizeInt;
  SecondWord: RawByteString;
begin
  Result := False;
  PhraseEnd := FirstEnd;
  Replacement := '';
  if (FirstWord <> 'вниз') and (FirstWord <> 'йти') then
    Exit;

  P := FirstEnd;
  while (P <= Length(Source)) and IsSpaceByte(Source[P]) do
    Inc(P);
  if P = FirstEnd then
    Exit;

  SecondEnd := ScanIdentifierEnd(Source, P);
  if SecondEnd = P then
    Exit;
  SecondWord := FoldUkrainian(Copy(Source, P, SecondEnd - P));
  if SecondWord <> 'до' then
    Exit;

  if FirstWord = 'вниз' then
    Replacement := 'downto'
  else
    Replacement := 'goto';
  PhraseEnd := SecondEnd;
  Result := True;
end;

function SkipString(const Source: RawByteString; const StartAt: SizeInt;
  out EndAt: SizeInt): Boolean;
var
  P: SizeInt;
begin
  P := StartAt + 1;
  while P <= Length(Source) do
  begin
    if Source[P] = '''' then
    begin
      if (P < Length(Source)) and (Source[P + 1] = '''') then
        Inc(P, 2)
      else
      begin
        EndAt := P + 1;
        Exit(True);
      end;
    end
    else
      Inc(P);
  end;
  EndAt := Length(Source) + 1;
  Result := False;
end;

function StartsAt(const Source: RawByteString; const Position: SizeInt;
  const Pair: RawByteString): Boolean;
begin
  Result := (Position + Length(Pair) - 1 <= Length(Source)) and
    (Copy(Source, Position, Length(Pair)) = Pair);
end;

function SkipComment(const Source: RawByteString; const StartAt: SizeInt;
  out EndAt: SizeInt): Boolean;
var
  P, Depth: SizeInt;
begin
  P := StartAt;
  Depth := 1;
  if Source[P] = '{' then
  begin
    Inc(P);
    while P <= Length(Source) do
    begin
      if Source[P] = '{' then
        Inc(Depth)
      else if Source[P] = '}' then
      begin
        Dec(Depth);
        if Depth = 0 then
        begin
          EndAt := P + 1;
          Exit(True);
        end;
      end;
      Inc(P);
    end;
  end
  else
  begin
    Inc(P, 2);
    while P <= Length(Source) do
    begin
      if StartsAt(Source, P, '(*') then
      begin
        Inc(Depth);
        Inc(P, 2);
      end
      else if StartsAt(Source, P, '*)') then
      begin
        Dec(Depth);
        Inc(P, 2);
        if Depth = 0 then
        begin
          EndAt := P;
          Exit(True);
        end;
      end
      else
        Inc(P);
    end;
  end;
  EndAt := Length(Source) + 1;
  Result := False;
end;

function SkipLineComment(const Source: RawByteString; const StartAt: SizeInt;
  out EndAt: SizeInt): Boolean;
var
  P: SizeInt;
begin
  P := StartAt + 2;
  while (P <= Length(Source)) and (Source[P] <> #10) and
        (Source[P] <> #13) do
    Inc(P);
  EndAt := P;
  Result := True;
end;

function TranslatePascalUA(const Source: RawByteString;
  out OutputText: RawByteString; out SourceMap: TPascalUASourceMap;
  out ErrorMessage: RawByteString): Boolean;
var
  P, TokenEnd, PhraseEnd, CommentEnd, BadAt: SizeInt;
  WordText, FoldedWord, Replacement, Mangled: RawByteString;
  IsPhrase: Boolean;
begin
  Result := False;
  OutputText := '';
  SourceMap := nil;
  ErrorMessage := '';

  if Length(Source) > MaxSourceBytes then
  begin
    SetFailure(Source, 1, 'джерело перевищує 16 MiB', ErrorMessage);
    Exit;
  end;

  if not ValidUtf8(Source, BadAt) then
  begin
    SetFailure(Source, BadAt, 'некоректний UTF-8 або нульовий байт', ErrorMessage);
    Exit;
  end;

  P := 1;
  { UTF-8 BOM is a file marker, not part of the first identifier. }
  if StartsAt(Source, P, #$EF#$BB#$BF) then
  begin
    AppendMapped(Source, P, 3, OutputText, SourceMap);
    if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
    Inc(P, 3);
  end;

  while P <= Length(Source) do
  begin
    { Рядки не скануються як код. }
    if Source[P] = '''' then
    begin
      if not SkipString(Source, P, TokenEnd) then
      begin
        SetFailure(Source, P, 'незакритий рядковий літерал', ErrorMessage);
        Exit;
      end;
      AppendMapped(Source, P, TokenEnd - P, OutputText, SourceMap);
      if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      P := TokenEnd;
      Continue;
    end;

    { Коментарі та директиви компілятора копіюються байт у байт. }
    if (Source[P] = '{') or StartsAt(Source, P, '(*') then
    begin
      if not SkipComment(Source, P, CommentEnd) then
      begin
        SetFailure(Source, P, 'незакритий коментар або директива', ErrorMessage);
        Exit;
      end;
      AppendMapped(Source, P, CommentEnd - P, OutputText, SourceMap);
      if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      P := CommentEnd;
      Continue;
    end;

    if StartsAt(Source, P, '//') then
    begin
      SkipLineComment(Source, P, CommentEnd);
      AppendMapped(Source, P, CommentEnd - P, OutputText, SourceMap);
      if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      P := CommentEnd;
      Continue;
    end;

    { FPC escape marker: &identifier remains an identifier, never a keyword.
      Cyrillic names still need the same collision-free ASCII encoding. }
    if (Source[P] = '&') and IsIdentifierByte(Source, P + 1, True) then
    begin
      TokenEnd := ScanIdentifierEnd(Source, P + 1);
      WordText := Copy(Source, P + 1, TokenEnd - P - 1);
      FoldedWord := FoldUkrainian(WordText);
      if HasNonAscii(WordText) or (Pos(ManglingPrefix, FoldedWord) = 1) then
      begin
        if not MangleIdentifier(WordText, Mangled) then
        begin
          SetFailure(Source, P,
            'екранований ідентифікатор задовгий для оборотного кодування',
            ErrorMessage);
          Exit;
        end;
        AppendReplacement(P, TokenEnd - P, '&' + Mangled,
          OutputText, SourceMap);
      end
      else
        AppendMapped(Source, P, TokenEnd - P, OutputText, SourceMap);
      if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      P := TokenEnd;
      Continue;
    end;

    if IsIdentifierByte(Source, P, True) then
    begin
      TokenEnd := ScanIdentifierEnd(Source, P);
      WordText := Copy(Source, P, TokenEnd - P);
      FoldedWord := FoldUkrainian(WordText);

      IsPhrase := TryTwoWordPhrase(Source, FoldedWord, TokenEnd,
        PhraseEnd, Replacement);
      if IsPhrase then
      begin
        AppendReplacement(P, PhraseEnd - P, Replacement,
          OutputText, SourceMap);
        if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
        P := PhraseEnd;
        Continue;
      end;

      Replacement := KeywordTarget(FoldedWord);
      if Replacement <> '' then
      begin
        AppendReplacement(P, TokenEnd - P, Replacement,
          OutputText, SourceMap);
        if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
        P := TokenEnd;
        Continue;
      end;

      { FPC-ідентифікатори ASCII. Кодуємо кириличні назви у wsmua_u_<hex>.
        Простір wsmua_ зарезервовано: його ASCII-назви теж кодуються, але
        окремим тегом wsmua_a_, отже зворотне декодування не має колізій. }
      if HasNonAscii(WordText) or (Pos(ManglingPrefix, FoldedWord) = 1) then
      begin
        if not MangleIdentifier(WordText, Mangled) then
        begin
          SetFailure(Source, P,
            'ідентифікатор задовгий для оборотного кодування (межа FPC: 127 байтів)',
            ErrorMessage);
          Exit;
        end;
        AppendReplacement(P, TokenEnd - P, Mangled, OutputText, SourceMap);
        if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      end
      else
      begin
        AppendMapped(Source, P, TokenEnd - P, OutputText, SourceMap);
        if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
      end;
      P := TokenEnd;
      Continue;
    end;

    { Звичайні байти — пробіли, числа й оператори — копіюються ділянкою. }
    TokenEnd := P + 1;
    while TokenEnd <= Length(Source) do
    begin
      if (Source[TokenEnd] = '''') or (Source[TokenEnd] = '{') or
         StartsAt(Source, TokenEnd, '(*') or StartsAt(Source, TokenEnd, '//') or
         IsIdentifierByte(Source, TokenEnd, True) then
        Break;
      Inc(TokenEnd);
    end;
    AppendMapped(Source, P, TokenEnd - P, OutputText, SourceMap);
    if not OutputWithinLimit(Source, P, OutputText, ErrorMessage) then Exit;
    P := TokenEnd;

    if Length(OutputText) > MaxOutputBytes then
    begin
      SetFailure(Source, P, 'результат перевищує 32 MiB', ErrorMessage);
      Exit;
    end;
  end;

  if Length(OutputText) > MaxOutputBytes then
  begin
    SetFailure(Source, Length(Source) + 1, 'результат перевищує 32 MiB',
      ErrorMessage);
    Exit;
  end;
  Result := True;
end;

function MapPascalUASourceOffsetToOutput(const SourceMap: TPascalUASourceMap;
  const SourceOffset: SizeInt; out OutputOffset: SizeInt): Boolean;
var
  I: SizeInt;
  Entry: TPascalUASourceMapEntry;
begin
  Result := False;
  OutputOffset := 0;
  for I := Low(SourceMap) to High(SourceMap) do
  begin
    Entry := SourceMap[I];
    if (SourceOffset >= Entry.SourceOffset) and
       (SourceOffset < Entry.SourceOffset + Entry.SourceLength) then
    begin
      if Entry.Transformed then
        OutputOffset := Entry.OutputOffset
      else
        OutputOffset := Entry.OutputOffset + SourceOffset - Entry.SourceOffset;
      Exit(True);
    end;
    if SourceOffset = Entry.SourceOffset + Entry.SourceLength then
    begin
      OutputOffset := Entry.OutputOffset + Entry.OutputLength;
      Result := True;
    end;
  end;
  if Length(SourceMap) = 0 then
    Result := SourceOffset = 0;
end;

function MapPascalUAOutputOffsetToSource(const SourceMap: TPascalUASourceMap;
  const OutputOffset: SizeInt; out SourceOffset: SizeInt): Boolean;
var
  I: SizeInt;
  Entry: TPascalUASourceMapEntry;
begin
  Result := False;
  SourceOffset := 0;
  for I := Low(SourceMap) to High(SourceMap) do
  begin
    Entry := SourceMap[I];
    if (OutputOffset >= Entry.OutputOffset) and
       (OutputOffset < Entry.OutputOffset + Entry.OutputLength) then
    begin
      if Entry.Transformed then
        SourceOffset := Entry.SourceOffset
      else
        SourceOffset := Entry.SourceOffset + OutputOffset - Entry.OutputOffset;
      Exit(True);
    end;
    if OutputOffset = Entry.OutputOffset + Entry.OutputLength then
    begin
      SourceOffset := Entry.SourceOffset + Entry.SourceLength;
      Result := True;
    end;
  end;
  if Length(SourceMap) = 0 then
    Result := OutputOffset = 0;
end;

end.
