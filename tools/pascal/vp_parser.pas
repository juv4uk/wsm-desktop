{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Розбірний аналізатор підмножини Pascal: вирази, присвоєння, if/while/repeat,
  виклики, блок begin..end, оголошення процедур. Нічого не генерує — лише
  каже, чи текст належить підмножині, і де саме ні. }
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
{ True — текст належить підмножині. При відмові ErrorAt вказує зсув. }
function ParseProgram(var P: TParser): Boolean;

implementation

procedure Advance(var P: TParser);
begin
  P.Tok := ScanNext(P.Sc);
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
    if P.Src[P.Tok.Start + I] <> Word[I] then
      Exit;
    Inc(I);
  end;
  Result := (Word[I] = #0) and (I = P.Tok.Len);
end;

procedure Fail(var P: TParser);
begin
  if not P.Failed then
  begin
    P.Failed := True;
    P.ErrorAt := P.Tok.Start;
    P.ErrorKind := P.Tok.Kind;
  end;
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
  Result := True;
end;

function ExpectIdent(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.Tok.Kind <> tkIdent then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  Result := True;
end;

function ParseExpr(var P: TParser): Boolean; forward;

{ Множник: число, рядок, ім'я, виклик, дужки, унарний мінус. }
function ParseFactor(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  case P.Tok.Kind of
    tkNumber, tkString:
      begin
        Advance(P);
        Result := True;
      end;
    tkIdent:
      begin
        Advance(P);
        if P.Tok.Kind = tkLParen then
        begin
          Advance(P);
          while (not P.Failed) and (P.Tok.Kind <> tkRParen) do
          begin
            if not ParseExpr(P) then
              Exit;
            if P.Tok.Kind = tkComma then
              Advance(P)
            else
              Break;
          end;
          Result := Expect(P, tkRParen);
        end
        else
          Result := True;
      end;
    tkLParen:
      begin
        Advance(P);
        if not ParseExpr(P) then
          Exit;
        Result := Expect(P, tkRParen);
      end;
    tkMinus:
      begin
        Advance(P);
        Result := ParseFactor(P);
      end;
  else
    Fail(P);
  end;
end;

function ParseTerm(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseFactor(P) then
    Exit;
  while (not P.Failed) and ((P.Tok.Kind = tkStar) or (P.Tok.Kind = tkSlash)) do
  begin
    Advance(P);
    if not ParseFactor(P) then
      Exit;
  end;
  Result := True;
end;

function ParseExpr(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseTerm(P) then
    Exit;
  while (not P.Failed) and ((P.Tok.Kind = tkPlus) or (P.Tok.Kind = tkMinus)) do
  begin
    Advance(P);
    if not ParseTerm(P) then
      Exit;
  end;
  Result := True;
end;

{ Умова: вираз [оператор вираз]. }
function ParseCond(var P: TParser): Boolean;
begin
  Result := False;
  if not ParseExpr(P) then
    Exit;
  case P.Tok.Kind of
    tkEq, tkNe, tkLt, tkLe, tkGt, tkGe:
      begin
        Advance(P);
        Result := ParseExpr(P);
      end;
  else
    Result := True;
  end;
end;

function ParseStmt(var P: TParser): Boolean; forward;

function ParseBlock(var P: TParser): Boolean;
begin
  Result := False;
  if not IdentIs(P, 'begin') then
  begin
    Fail(P);
    Exit;
  end;
  Advance(P);
  while (not P.Failed) and (not IdentIs(P, 'end')) and (P.Tok.Kind <> tkEnd) do
  begin
    if not ParseStmt(P) then
      Exit;
    if P.Tok.Kind = tkSemi then
      Advance(P);
  end;
  Result := IdentIs(P, 'end');
  if Result then
    Advance(P)
  else
    Fail(P);
end;

function ParseStmt(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;

  if IdentIs(P, 'begin') then
    Exit(ParseBlock(P));

  if IdentIs(P, 'if') then
  begin
    Advance(P);
    if not ParseCond(P) then
      Exit;
    if not IdentIs(P, 'then') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    if not ParseStmt(P) then
      Exit;
    if IdentIs(P, 'else') then
    begin
      Advance(P);
      Exit(ParseStmt(P));
    end;
    Exit(True);
  end;

  if IdentIs(P, 'while') then
  begin
    Advance(P);
    if not ParseCond(P) then
      Exit;
    if not IdentIs(P, 'do') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    Exit(ParseStmt(P));
  end;

  if IdentIs(P, 'repeat') then
  begin
    Advance(P);
    while (not P.Failed) and (not IdentIs(P, 'until')) do
    begin
      if not ParseStmt(P) then
        Exit;
      if P.Tok.Kind = tkSemi then
        Advance(P);
    end;
    if not IdentIs(P, 'until') then
    begin
      Fail(P);
      Exit;
    end;
    Advance(P);
    Exit(ParseCond(P));
  end;

  { Присвоєння або виклик. }
  if P.Tok.Kind = tkIdent then
  begin
    Advance(P);
    if P.Tok.Kind = tkAssign then
    begin
      Advance(P);
      Exit(ParseExpr(P));
    end;
    if P.Tok.Kind = tkLParen then
    begin
      Advance(P);
      while (not P.Failed) and (P.Tok.Kind <> tkRParen) do
      begin
        if not ParseExpr(P) then
          Exit;
        if P.Tok.Kind = tkComma then
          Advance(P)
        else
          Break;
      end;
      Exit(Expect(P, tkRParen));
    end;
    { Голий ідентифікатор як оператор — теж припустимо (виклик без дужок). }
    Exit(True);
  end;

  Fail(P);
end;

{ program Name; [оголошення процедур] begin ... end. }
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

  while (not P.Failed) and IdentIs(P, 'procedure') do
  begin
    Advance(P);
    if not ExpectIdent(P) then
      Exit;
    if not Expect(P, tkSemi) then
      Exit;
    while (not P.Failed) and (not IdentIs(P, 'begin')) and (P.Tok.Kind <> tkEnd) do
    begin
      if not ParseStmt(P) then
        Exit;
      if P.Tok.Kind = tkSemi then
        Advance(P);
    end;
    if not ParseBlock(P) then
      Exit;
    if not Expect(P, tkSemi) then
      Exit;
  end;

  if not ParseBlock(P) then
    Exit;
  if P.Tok.Kind <> tkDot then
  begin
    Fail(P);
    Exit;
  end;
  Result := not P.Failed;
end;

procedure ParseInit(var P: TParser; Src: PChar; Len: LongInt);
begin
  P.Src := Src;
  P.Failed := False;
  P.ErrorAt := 0;
  P.ErrorKind := tkEnd;
  ScanInit(P.Sc, Src, Len);
  P.Tok := ScanNext(P.Sc);
end;

end.
