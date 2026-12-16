{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed синтаксичний аналізатор strict Pascal nucleus.
  Парсер не будує машинний код і не додає семантику FPC. }

unit kistochka_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast, kistochka_expression;

type
  TParseErrorCode = (
    peNone,
    peLexical,
    peForbiddenConstruct,
    peUnexpectedToken,
    peExpectedIdentifier,
    peExpectedType,
    peExpectedStatement,
    peTrailingInput,
    peNestingLimit,
    peAstFailure
  );

  TParseError = record
    Code: TParseErrorCode;
    LexError: TLexError;
    TokenKind: TTokenKind;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
  end;

function ParseSourceInternal(Source: PChar; SourceLength: LongInt;
  Arena: PAstArena; var Error: TParseError): Boolean;
var
  P: TParser;
begin
  P.Failed := False;
  P.NestingDepth := 0;
  P.Arena := Arena;
  P.LastEndOffset := 0;
  P.Error.Code := peNone;
  P.Error.LexError := leNone;
  P.Error.TokenKind := tkEof;
  P.Error.Offset := 0;
  P.Error.Line := 1;
  P.Error.Column := 1;
  LexerInit(P.Lexer, Source, SourceLength);
  P.Current.Kind := tkInvalid;
  P.Current.Offset := 0;
  P.Current.Length := 0;
  P.Current.Line := 1;
  P.Current.Column := 1;
  P.Current.NumberValue := 0;
  Advance(P);

  if not P.Failed then
  begin
    if P.Current.Kind = tkProgram then
      ParseProgram(P)
    else
      SetFailure(P, peUnexpectedToken);
  end;

  if not P.Failed and (P.Current.Kind <> tkEof) then
    SetFailure(P, peTrailingInput);

  if not P.Failed and (P.Arena <> nil) and
     not AstValidate(P.Arena^) then
    SetFailure(P, peAstFailure);

  Error := P.Error;
  Result := not P.Failed;
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
begin
  Result := ParseSourceInternal(Source, SourceLength, nil, Error);
end;

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Error: TParseError): Boolean;
begin
  AstInit(Arena, SourceLength);
  Result := ParseSourceInternal(Source, SourceLength, @Arena, Error);
end;

end.
end.
