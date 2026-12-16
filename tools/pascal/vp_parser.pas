{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Рекурсивний parser синтаксичного ядра Pascal Core 0.1.
  Не генерує код і не виконує програм. Немає heap-об'єктів/рядків. }
unit vp_parser;

{$mode objfpc}{$H+}

interface

uses
  vp_lexer;

type
  TParser = record
    Sc: TScanner;
    Tok: TToken;
    Src: PChar;
    ErrorAt: LongInt;
    ErrorKind: TKind;
    Failed: Boolean;
  end;

procedure ParseInit(var P: TParser; Src: PChar; Len: LongInt);
{ True — джерело належить синтаксичному ядру. ErrorAt — перша відмова. }
function ParseProgram(var P: TParser): Boolean;

implementation

procedure Fail(var P: TParser);
begin
  if not P.Failed then
  begin
    P.Failed := True;
    P.ErrorAt := P.Tok.Start;
    P.ErrorKind := P.Tok.Kind;
  end;
end;

procedure Advance(var P: TParser);
begin
  if P.Failed then
    Exit;
  P.Tok := ScanNext(P.Sc);
  if P.Tok.Kind = tkBad then
    Fail(P);
end;

function IdentIs(const P: TParser; const Word: PChar): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if P.Tok.Kind <> tkIdent then
    Exit;
  I := 0;
  while (Word[I] <> #0) and (I < P.Tok.Len) do
  begin
    if UpCase(P.Src[P.Tok.Start + I]) <> UpCase(Word[I]) then
      Exit;
    Inc(I);
  end;
  Result := (Word[I] = #0) and (I = P.Tok.Len);
end;

function Expect(var P: TParser; K: TKind): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.Tok.Kind <> K then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  Result := not P.Failed;
end;

function ExpectIdent(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed or (P.Tok.Kind <> tkIdent) then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  Result := not P.Failed;
end;

function ParseExpression(var P: TParser): Boolean; forward;
function ParseStatement(var P: TParser): Boolean; forward;
function ParseDeclarations(var P: TParser): Boolean; forward;
function ParseType(var P: TParser): Boolean; forward;

function IsForbiddenTypeName(const P: TParser): Boolean;
begin
  Result := IdentIs(P, 'class') or IdentIs(P, 'object') or
    IdentIs(P, 'interface') or IdentIs(P, 'dispinterface') or
    IdentIs(P, 'ansistring') or IdentIs(P, 'unicodestring') or
    IdentIs(P, 'widestring') or IdentIs(P, 'shortstring') or
    IdentIs(P, 'string') or IdentIs(P, 'variant') or
    IdentIs(P, 'olevariant');
end;

function IsSectionStart(const P: TParser): Boolean;
begin
  Result := IdentIs(P, 'const') or IdentIs(P, 'type') or
    IdentIs(P, 'var') or IdentIs(P, 'procedure') or
    IdentIs(P, 'function') or IdentIs(P, 'begin');
end;

function ParseIdentList(var P: TParser): Boolean;
begin
  Result := False;
  if not ExpectIdent(P) then
    Exit;
  while P.Tok.Kind = tkComma do
  begin
    Advance(P);
    if not ExpectIdent(P) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseConstSection(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { const }
  if P.Failed or IsSectionStart(P) then
  begin
    Fail(P);
    Exit;
  end;
  while (not P.Failed) and (P.Tok.Kind = tkIdent) and
    (not IsSectionStart(P)) do
  begin
    Advance(P);
    if not Expect(P, tkEq) then
      Exit;
    if not ParseExpression(P) then
      Exit;
    if not Expect(P, tkSemi) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseEnum(var P: TParser): Boolean;
begin
  Result := False;
  if not Expect(P, tkLParen) then
    Exit;
  if not ParseIdentList(P) then
    Exit;
  Result := Expect(P, tkRParen);
end;

function ParseRecord(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { record }
  while (not P.Failed) and (not IdentIs(P, 'end')) do
  begin
    if P.Tok.Kind = tkEnd then
    begin
      Fail(P);
      Exit;
    end;
    if not ParseIdentList(P) then
      Exit;
    if not Expect(P, tkColon) then
      Exit;
    if not ParseType(P) then
      Exit;
    if P.Tok.Kind = tkSemi then
      Advance(P)
    else if not IdentIs(P, 'end') then
    begin
      Fail(P);
      Exit;
    end;
  end;
  Result := IdentIs(P, 'end');
  if Result then
    Advance(P)
  else
    Fail(P);
end;

function ParseArrayType(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { array }
  if not Expect(P, tkLBrack) then
    Exit;
  repeat
    if not ParseExpression(P) then
      Exit;
    if not Expect(P, tkRange) then
      Exit;
    if not ParseExpression(P) then
      Exit;
    if P.Tok.Kind <> tkComma then
      Break;
    Advance(P);
  until P.Failed;
  if not Expect(P, tkRBrack) then
    Exit;
  if not IdentIs(P, 'of') then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  Result := ParseType(P);
end;

function ParseType(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.Tok.Kind = tkCaret then
  begin
    Advance(P);
    if (P.Tok.Kind <> tkIdent) or IsForbiddenTypeName(P) then
    begin
      Fail(P);
      Exit;
    end;
    Exit(ExpectIdent(P));
  end;
  if P.Tok.Kind = tkLParen then
    Exit(ParseEnum(P));
  if P.Tok.Kind <> tkIdent then
  begin
    Fail(P);
    Exit;
  end;
  if IsForbiddenTypeName(P) then
  begin
    Fail(P);
    Exit;
  end;
  if IdentIs(P, 'record') then
    Exit(ParseRecord(P));
  if IdentIs(P, 'array') then
    Exit(ParseArrayType(P));
  Advance(P);
  Result := not P.Failed;
end;

function ParseTypeSection(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { type }
  if P.Failed or IsSectionStart(P) then
  begin
    Fail(P);
    Exit;
  end;
  while (not P.Failed) and (P.Tok.Kind = tkIdent) and
    (not IsSectionStart(P)) do
  begin
    if not ExpectIdent(P) then
      Exit;
    if not Expect(P, tkEq) then
      Exit;
    if not ParseType(P) then
      Exit;
    if not Expect(P, tkSemi) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseVarSection(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { var }
  if P.Failed or IsSectionStart(P) then
  begin
    Fail(P);
    Exit;
  end;
  while (not P.Failed) and (P.Tok.Kind = tkIdent) and
    (not IsSectionStart(P)) do
  begin
    if not ParseIdentList(P) then
      Exit;
    if not Expect(P, tkColon) then
      Exit;
    if not ParseType(P) then
      Exit;
    if not Expect(P, tkSemi) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseParameters(var P: TParser): Boolean;
begin
  Result := False;
  if P.Tok.Kind <> tkLParen then
  begin
    Result := True;
    Exit;
  end;
  Advance(P);
  if P.Tok.Kind = tkRParen then
  begin
    Advance(P);
    Result := not P.Failed;
    Exit;
  end;
  repeat
    if IdentIs(P, 'var') or IdentIs(P, 'const') then
      Advance(P);
    if not ParseIdentList(P) then
      Exit;
    if not Expect(P, tkColon) then
      Exit;
    if not ParseType(P) then
      Exit;
    if P.Tok.Kind <> tkSemi then
      Break;
    Advance(P);
  until P.Failed;
  Result := Expect(P, tkRParen);
end;

function ParseRoutine(var P: TParser): Boolean;
var
  IsFunction: Boolean;
begin
  Result := False;
  IsFunction := IdentIs(P, 'function');
  Advance(P);
  if not ExpectIdent(P) then
    Exit;
  if not ParseParameters(P) then
    Exit;
  if IsFunction then
  begin
    if not Expect(P, tkColon) then
      Exit;
    if not ParseType(P) then
      Exit;
  end;
  if not Expect(P, tkSemi) then
    Exit;
  if not ParseDeclarations(P) then
    Exit;
  if not IdentIs(P, 'begin') then
  begin
    Fail(P);
    Exit;
  end;
  if not ParseStatement(P) then
    Exit;
  Result := Expect(P, tkSemi);
end;

function ParseDeclarations(var P: TParser): Boolean;
begin
  Result := False;
  while not P.Failed do
  begin
    if IdentIs(P, 'const') then
    begin
      if not ParseConstSection(P) then
        Exit;
    end
    else if IdentIs(P, 'type') then
    begin
      if not ParseTypeSection(P) then
        Exit;
    end
    else if IdentIs(P, 'var') then
    begin
      if not ParseVarSection(P) then
        Exit;
    end
    else if IdentIs(P, 'procedure') or IdentIs(P, 'function') then
    begin
      if not ParseRoutine(P) then
        Exit;
    end
    else
      Break;
  end;
  Result := not P.Failed;
end;

function ParseDesignator(var P: TParser): Boolean; forward;
function ParseCallArguments(var P: TParser): Boolean; forward;

function ParseFactor(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if (P.Tok.Kind = tkPlus) or (P.Tok.Kind = tkMinus) or
    (P.Tok.Kind = tkAt) or IdentIs(P, 'not') then
  begin
    Advance(P);
    Exit(ParseFactor(P));
  end;
  case P.Tok.Kind of
    tkNumber, tkString:
      begin
        Advance(P);
        Result := not P.Failed;
      end;
    tkIdent:
      begin
        if IsForbiddenTypeName(P) then
        begin
          Fail(P);
          Exit;
        end;
        if not ParseDesignator(P) then
          Exit;
        if P.Tok.Kind = tkLParen then
          Result := ParseCallArguments(P)
        else
          Result := not P.Failed;
      end;
    tkLParen:
      begin
        Advance(P);
        if not ParseExpression(P) then
          Exit;
        Result := Expect(P, tkRParen);
      end;
  else
    Fail(P);
  end;
end;

function IsTermOperator(const P: TParser): Boolean;
begin
  Result := (P.Tok.Kind = tkStar) or (P.Tok.Kind = tkSlash) or
    IdentIs(P, 'div') or IdentIs(P, 'mod') or IdentIs(P, 'and') or
    IdentIs(P, 'shl') or IdentIs(P, 'shr');
end;

function IsSimpleOperator(const P: TParser): Boolean;
begin
  Result := (P.Tok.Kind = tkPlus) or (P.Tok.Kind = tkMinus) or
    IdentIs(P, 'or') or IdentIs(P, 'xor');
end;

function ParseTerm(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseFactor(P) then
    Exit;
  while (not P.Failed) and IsTermOperator(P) do
  begin
    Advance(P);
    if not ParseFactor(P) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseSimpleExpression(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseTerm(P) then
    Exit;
  while (not P.Failed) and IsSimpleOperator(P) do
  begin
    Advance(P);
    if not ParseTerm(P) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseExpression(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseSimpleExpression(P) then
    Exit;
  if (P.Tok.Kind = tkEq) or (P.Tok.Kind = tkNe) or
    (P.Tok.Kind = tkLt) or (P.Tok.Kind = tkLe) or
    (P.Tok.Kind = tkGt) or (P.Tok.Kind = tkGe) then
  begin
    Advance(P);
    if not ParseSimpleExpression(P) then
      Exit;
  end;
  Result := not P.Failed;
end;

function ParseDesignator(var P: TParser): Boolean;
begin
  Result := False;
  if not ExpectIdent(P) then
    Exit;
  while not P.Failed do
  begin
    if P.Tok.Kind = tkDot then
    begin
      Advance(P);
      if not ExpectIdent(P) then
        Exit;
    end
    else if P.Tok.Kind = tkLBrack then
    begin
      Advance(P);
      if not ParseExpression(P) then
        Exit;
      while P.Tok.Kind = tkComma do
      begin
        Advance(P);
        if not ParseExpression(P) then
          Exit;
      end;
      if not Expect(P, tkRBrack) then
        Exit;
    end
    else if P.Tok.Kind = tkCaret then
      Advance(P)
    else
      Break;
  end;
  Result := not P.Failed;
end;

function ParseCallArguments(var P: TParser): Boolean;
begin
  Result := False;
  if not Expect(P, tkLParen) then
    Exit;
  if P.Tok.Kind = tkRParen then
  begin
    Advance(P);
    Result := not P.Failed;
    Exit;
  end;
  repeat
    if not ParseExpression(P) then
      Exit;
    if P.Tok.Kind <> tkComma then
      Break;
    Advance(P);
  until P.Failed;
  Result := Expect(P, tkRParen);
end;

function ParseStatementList(var P: TParser; const Terminator: PChar): Boolean;
begin
  Result := False;
  while (not P.Failed) and (not IdentIs(P, Terminator)) do
  begin
    if P.Tok.Kind = tkEnd then
    begin
      Fail(P);
      Exit;
    end;
    if not ParseStatement(P) then
      Exit;
    if P.Tok.Kind = tkSemi then
    begin
      repeat
        Advance(P);
      until (P.Tok.Kind <> tkSemi) or P.Failed;
    end
    else if not IdentIs(P, Terminator) then
    begin
      Fail(P);
      Exit;
    end;
  end;
  Result := not P.Failed and IdentIs(P, Terminator);
end;

function ParseBlock(var P: TParser): Boolean;
begin
  Result := False;
  if not IdentIs(P, 'begin') then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  if not ParseStatementList(P, 'end') then
    Exit;
  Result := ExpectIdent(P);
end;

function ParseCase(var P: TParser): Boolean;
begin
  Result := False;
  Advance(P); { case }
  if not ParseExpression(P) then
    Exit;
  if not IdentIs(P, 'of') then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  while (not P.Failed) and (not IdentIs(P, 'else')) and
    (not IdentIs(P, 'end')) do
  begin
    if not ParseExpression(P) then
      Exit;
    while P.Tok.Kind = tkComma do
    begin
      Advance(P);
      if not ParseExpression(P) then
        Exit;
    end;
    if not Expect(P, tkColon) then
      Exit;
    if not ParseStatement(P) then
      Exit;
    if P.Tok.Kind = tkSemi then
    begin
      repeat
        Advance(P);
      until (P.Tok.Kind <> tkSemi) or P.Failed;
    end
    else if not IdentIs(P, 'end') and not IdentIs(P, 'else') then
    begin
      Fail(P);
      Exit;
    end;
  end;
  if IdentIs(P, 'else') then
  begin
    Advance(P);
    if not ParseStatementList(P, 'end') then
      Exit;
  end;
  Result := ExpectIdent(P); { end }
end;

function ParseStatement(var P: TParser): Boolean;
var
  IsDown: Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;

  if IdentIs(P, 'begin') then
    Exit(ParseBlock(P));

  if IdentIs(P, 'if') then
  begin
    Advance(P);
    if not ParseExpression(P) then
      Exit;
    if not IdentIs(P, 'then') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    if not ParseStatement(P) then
      Exit;
    if IdentIs(P, 'else') then
    begin
      Advance(P);
      Exit(ParseStatement(P));
    end;
    Exit(not P.Failed);
  end;

  if IdentIs(P, 'while') then
  begin
    Advance(P);
    if not ParseExpression(P) then
      Exit;
    if not IdentIs(P, 'do') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    Exit(ParseStatement(P));
  end;

  if IdentIs(P, 'repeat') then
  begin
    Advance(P);
    if not ParseStatementList(P, 'until') then
      Exit;
    Advance(P);
    Exit(ParseExpression(P));
  end;

  if IdentIs(P, 'for') then
  begin
    Advance(P);
    if not ExpectIdent(P) then
      Exit;
    if not Expect(P, tkAssign) then
      Exit;
    if not ParseExpression(P) then
      Exit;
    IsDown := IdentIs(P, 'downto');
    if not IsDown and not IdentIs(P, 'to') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    if not ParseExpression(P) then
      Exit;
    if not IdentIs(P, 'do') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    Exit(ParseStatement(P));
  end;

  if IdentIs(P, 'case') then
    Exit(ParseCase(P));

  if P.Tok.Kind = tkIdent then
  begin
    if IsForbiddenTypeName(P) then
    begin
      Fail(P);
      Exit;
    end;
    if not ParseDesignator(P) then
      Exit;
    if P.Tok.Kind = tkAssign then
    begin
      Advance(P);
      Exit(ParseExpression(P));
    end;
    if P.Tok.Kind = tkLParen then
      Exit(ParseCallArguments(P));
    { Безаргументний виклик процедури. }
    Exit(not P.Failed);
  end;

  Fail(P);
end;

function ParseProgram(var P: TParser): Boolean;
begin
  Result := False;
  if not IdentIs(P, 'program') then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  if not ExpectIdent(P) then
    Exit;
  if not Expect(P, tkSemi) then
    Exit;
  if not ParseDeclarations(P) then
    Exit;
  if not ParseBlock(P) then
    Exit;
  if not Expect(P, tkDot) then
    Exit;
  Result := (P.Tok.Kind = tkEnd) and (not P.Failed);
  if not Result then
    Fail(P);
end;

procedure ParseInit(var P: TParser; Src: PChar; Len: LongInt);
begin
  P.Src := Src;
  P.Failed := False;
  P.ErrorAt := 0;
  P.ErrorKind := tkEnd;
  ScanInit(P.Sc, Src, Len);
  P.Tok := ScanNext(P.Sc);
  if P.Tok.Kind = tkBad then
    Fail(P);
end;

end.
