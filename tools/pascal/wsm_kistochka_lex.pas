{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка — лексер простої підмножини Паскаля.

  Перший шар маленького прозорого компілятора: розбити джерело на
  токени. Нічого не знає про граматику — лише лексеми, позиції й
  помилки.

  Підмножина: ідентифікатори, числа, рядки, ключові слова, знаки,
  коментарі { } і (* *). Без директив, без діакритики в іменах.

  Використання: wsm-kistochka-lex ФАЙЛ.pas | --selftest }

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
  TLexer = record
    S: string;
    P, Line, Col: LongInt;
  end;

const
  KEYWORDS: array[0..20] of string = (
    'and', 'array', 'begin', 'case', 'const', 'div', 'do', 'else', 'end',
    'for', 'function', 'if', 'implementation', 'interface', 'mod', 'not',
    'or', 'procedure', 'program', 'record', 'unit');

function IsIdentStart(C: Char): Boolean;
begin
  Result := C in ['a'..'z', 'A'..'Z', '_'];
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := C in ['a'..'z', 'A'..'Z', '0'..'9', '_'];
end;

function IsKeyword(const S: string): Boolean;
var
  i: LongInt;
  L: string;
begin
  L := LowerCase(S);
  for i := 0 to High(KEYWORDS) do
    if KEYWORDS[i] = L then Exit(True);
  Result := False;
end;

procedure Advance(var L: TLexer);
begin
  if L.P > Length(L.S) then Exit;
  if L.S[L.P] = #10 then begin Inc(L.Line); L.Col := 1; end
  else Inc(L.Col);
  Inc(L.P);
end;

function NextToken(var L: TLexer): TToken;
var
  Start, SL, SC: LongInt;
  C: Char;
begin
  Result.Kind := tkEof;
  Result.Text := '';

  while L.P <= Length(L.S) do
  begin
    C := L.S[L.P];
    if C in [' ', #9, #10, #13] then Advance(L)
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
    else Break;
  end;

  SL := L.Line; SC := L.Col;
  Result.Line := SL; Result.Col := SC;
  if L.P > Length(L.S) then Exit;

  C := L.S[L.P];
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
end;

function KindName(K: TKind): string;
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
  else begin WriteLn('  FAIL  ', Name, '  ', Detail); Inc(Failures); end;
end;

function LexAll(const Src: string; out N, Err: LongInt): string;
var
  L: TLexer;
  T: TToken;
begin
  Result := ''; N := 0; Err := 0;
  L.S := Src; L.P := 1; L.Line := 1; L.Col := 1;
  repeat
    T := NextToken(L);
    if T.Kind = tkEof then Break;
    Inc(N);
    if T.Kind = tkError then Inc(Err);
    Result := Result + KindName(T.Kind) + ':' + T.Text + ' ';
  until False;
end;

var
  N, Err: LongInt;
  S: string;
  L: TLexer;
  T: TToken;
  F: TStringList;
begin
  if ParamCount = 0 then
  begin
    WriteLn('Використання: wsm-kistochka-lex ФАЙЛ.pas | --selftest');
    Halt(2);
  end;

  if ParamStr(1) = '--selftest' then
  begin
    WriteLn('== Лексер Кісточки ==');

    S := LexAll('program P; begin end.', N, Err);
    Check('program P; begin end. → 6 лексем', N = 6, Format('%d', [N]));
    Check('program — ключове слово', Pos('keyword:program', S) > 0, S);
    Check('P — ідентифікатор', Pos('ident:P', S) > 0, S);

    S := LexAll('x := 42', N, Err);
    Check(':= один токен', Pos('symbol::=', S) > 0, S);
    Check('число 42', Pos('number:42', S) > 0, S);

    LexAll('{ коментар } a', N, Err);
    Check('коментар { } пропущено', N = 1, Format('%d', [N]));

    LexAll('(* інший *) b', N, Err);
    Check('коментар (* *) пропущено', N = 1, Format('%d', [N]));

    S := LexAll('''рядок''', N, Err);
    Check('рядок у лапках', Pos('string:рядок', S) > 0, S);

    S := LexAll('a <= b', N, Err);
    Check('<= один токен', Pos('symbol:<=', S) > 0, S);

    LexAll('x := #', N, Err);
    Check('# дає помилку', Err = 1, Format('%d', [Err]));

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

  F := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(1));
    L.S := F.Text; L.P := 1; L.Line := 1; L.Col := 1;
    repeat
      T := NextToken(L);
      if T.Kind = tkEof then Break;
      WriteLn(Format('%d:%d %s %s', [T.Line, T.Col, KindName(T.Kind), T.Text]));
    until False;
  finally
    F.Free;
  end;
end.
