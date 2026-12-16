{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка — лексер простої підмножини Паскаля.

  Перший шар маленького прозорого компілятора: розбити джерело на
  токени. Нічого не розуміє про граматику — лише лексеми, позиції й
  помилки.

  Підмножина: ідентифікатори, числа, рядки, ключові слова, знаки,
  коментарі { } і (* *). Без директив, без діакритики в іменах.

  Використання: wsm-kistochka-lex ФАЙЛ.pas [--tokens]
               wsm-kistochka-lex --selftest }

program wsm_kistochka_lex;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

type
  TKind = (tkEof, tkIdent, tkNumber, tkString, tkKeyword, tkSymbol, tkError);

  TToken = record
    Kind: TKind;
    Text: string;
    Line, Col: LongInt;
  end;

const
  KEYWORDS: array[0..20] of string = (
    'and', 'array', 'begin', 'case', 'const', 'div', 'do', 'else', 'end',
    'for', 'function', 'if', 'implementation', 'interface', 'mod', 'not',
    'or', 'procedure', 'program', 'record', 'unit');

function IsIdentStart(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '_']);
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

function IsKeyword(const S: string): Boolean;
var
  i: LongInt;
  Low_: string;
begin
  Low_ := LowerCase(S);
  for i := 0 to High(KEYWORDS) do
    if KEYWORDS[i] = Low_ then Exit(True);
  Result := False;
end;

type
  TLexer = record
    S: string;
    P: LongInt;
    Line, Col: LongInt;
  end;

procedure Advance(var L: TLexer);
begin
  if L.P > Length(L.S) then Exit;
  if L.S[L.P] = #10 then
  begin
    Inc(L.Line);
    L.Col := 1;
  end
  else
    Inc(L.Col);
  Inc(L.P);
end;

function NextToken(var L: TLexer): TToken;
var
  StartLine, StartCol, Start: LongInt;
  C: Char;
begin
  Result.Kind := tkEof;
  Result.Text := '';
  Result.Line := L.Line;
  Result.Col := L.Col;

  { пропуски й коментарі }
  while L.P <= Length(L.S) do
  begin
    C := L.S[L.P];
    if C in [' ', #9, #10, #13] then
      Advance(L)
    else if C = '{' then
    begin
      while (L.P <= Length(L.S)) and (L.S[L.P] <> '}') do Advance(L);
      if L.P <= Length(L.S) then Advance(L);
    end
    else if (C = '(') and (L.P < Length(L.S)) and (L.S[L.P + 1] = '*') then
    begin
      Advance(L); Advance(L);
      while (L.P < Length(L.S)) and
            not ((L.S[L.P] = '*') and (L.S[L.P + 1] = ')')) do Advance(L);
      if L.P < Length(L.S) then begin Advance(L); Advance(L); end;
    end
    else
      Break;
  end;

  Result.Line := L.Line;
  Result.Col := L.Col;
  if L.P > Length(L.S) then Exit;

  C := L.S[L.P];
  StartLine := L.Line;
  StartCol := L.Col;

  if IsIdentStart(C) then
  begin
    Start := L.P;
    while (L.P <= Length(L.S)) and IsIdentChar(L.S[L.P]) do Advance(L);
    Result.Text := Copy(L.S, Start, L.P - Start);
    if IsKeyword(Result.Text) then Result.Kind := tkKeyword
    else Result.Kind := tkIdent;
  end
  else if C in ['0'..'9'] then
  begin
    Start := L.P;
    while (L.P <= Length(L.S)) and (L.S[L.P] in ['0'..'9']) do Advance(L);
    { $hex і x-суфікс не підтримуємо: підмножина проста }
    Result.Text := Copy(L.S, Start, L.P - Start);
    Result.Kind := tkNumber;
  end
  else if C = '''' then
  begin
    Advance(L);
    Start := L.P;
    while (L.P <= Length(L.S)) and (L.S[L.P] <> '''') do Advance(L);
    Result.Text := Copy(L.S, Start, L.P - Start);
    if L.P <= Length(L.S) then Advance(L);
    Result.Kind := tkString;
  end
  else if C in [':', ';', ',', '.', '(', ')', '[', ']', '^', '+', '-',
                '*', '/', '=', '<', '>', '@'] then
  begin
    Result.Text := C;
    Advance(L);
    { двоцифрові знаки }
    if L.P <= Length(L.S) then
    begin
      C := L.S[L.P];
      if ((Result.Text = ':') and (C = '=')) or
         ((Result.Text = '<') and (C in ['=', '>'])) or
         ((Result.Text = '>') and (C = '=')) or
         ((Result.Text = '.') and (C = '.')) then
      begin
        Result.Text := Result.Text + C;
        Advance(L);
      end;
    end;
    Result.Kind := tkSymbol;
  end
  else
  begin
    Result.Text := C;
    Advance(L);
    Result.Kind := tkError;
  end;

  Result.Line := StartLine;
  Result.Col := StartCol;
end;

function TokenKindName(K: TKind): string;
begin
  case K of
    tkEof: Result := 'eof';
    tkIdent: Result := 'ident';
    tkNumber: Result := 'number';
    tkString: Result := 'string';
    tkKeyword: Result := 'keyword';
    tkSymbol: Result := 'symbol';
    tkError: Result := 'ERROR';
  end;
end;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function LexAll(const Src: string; out N: LongInt; out Err: LongInt): string;
var
  L: TLexer;
  T: TToken;
begin
  Result := '';
  N := 0;
  Err := 0;
  L.S := Src; L.P := 1; L.Line := 1; L.Col := 1;
  repeat
    T := NextToken(L);
    if T.Kind = tkEof then Break;
    Inc(N);
    if T.Kind = tkError then Inc(Err);
    Result := Result + TokenKindName(T.Kind) + ':' + T.Text + ' ';
  until False;
end;

var
  Src, Toks: string;
  N, Err, i: LongInt;
  L: TLexer;
  T: TToken;
begin
  if ParamCount = 0 then
  begin
    WriteLn('Використання: wsm-kistochka-lex ФАЙЛ.pas | --selftest');
    Halt(2);
  end;

  if ParamStr(1) = '--selftest' then
  begin
    WriteLn('== Лексер Кісточки ==');

    Toks := LexAll('program P; begin end.', N, Err);
    { program P ; begin end . — шість лексем }
    Check('program P; begin end. → 6 токенів',
      N = 6, Format('%d', [N]));
    Check('program — ключове слово',
      Pos('keyword:program', Toks) > 0, Toks);
    Check('P — ідентифікатор', Pos('ident:P', Toks) > 0, Toks);

    LexAll('x := 42', N, Err);
    Check(':= один токен', Pos('symbol::=', LexAll('x := 42', N, Err)) > 0);
    Check('число 42', Pos('number:42', LexAll('x := 42', N, Err)) > 0);

    LexAll('{ коментар } a', N, Err);
    Check('коментар { } пропущено', N = 1, Format('%d', [N]));

    LexAll('(* інший *) b', N, Err);
    Check('коментар (* *) пропущено', N = 1, Format('%d', [N]));

    LexAll('''рядок''', N, Err);
    Check('рядок у лапках', Pos('string:рядок', LexAll('''рядок''', N, Err)) > 0);

    LexAll('a <= b', N, Err);
    Check('<= один токен', Pos('symbol:<=', LexAll('a <= b', N, Err)) > 0);

    LexAll('x := #', N, Err);
    Check('# дає помилку', Err = 1, Format('%d', [Err]));

    { позиції }
    L.S := 'ab' + #10 + 'cd'; L.P := 1; L.Line := 1; L.Col := 1;
    T := NextToken(L);
    Check('перший токен на 1:1', (T.Line = 1) and (T.Col = 1),
      Format('%d:%d', [T.Line, T.Col]));
    T := NextToken(L);
    Check('другий токен на 2:1', (T.Line = 2) and (T.Col = 1),
      Format('%d:%d', [T.Line, T.Col]));

    WriteLn;
    WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
    if Failures > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
    WriteLn('РЕЗУЛЬТАТ: OK');
    Halt(0);
  end;

  with TStringList.Create do
  try
    LoadFromFile(ParamStr(1));
    L.S := Text; L.P := 1; L.Line := 1; L.Col := 1;
    repeat
      T := NextToken(L);
      if T.Kind = tkEof then Break;
      WriteLn(Format('%d:%d %s %s', [T.Line, T.Col, TokenKindName(T.Kind), T.Text]));
    until False;
  finally
    Free;
  end;
end.
