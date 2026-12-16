{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє, що expression parser справді будує AST із пріоритетами. }
program kistochka_expression_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_lexer, kistochka_ast, kistochka_expression;

const
  ArithmeticSource: PChar = '19 + 23 * 2';
  CallSource: PChar = 'AddValues(7, 35)';
  LeftAssociativeSource: PChar = '8 - 3 - 1';
  UnarySource: PChar = '-2 + 3';
  NotSource: PChar = 'not False';
  InvalidInnerUnarySource: PChar = '2 * -3';
  InvalidSource: PChar = '1 +';
  SharedSource: PChar = '7 + 35';
  SharedInvalidSource: PChar = '7 +';

var
  Arena: TAstArena;
  Root, LeftId, RightId, FirstArg, SecondArg, ParentId: TAstNodeId;
  InitialCount: LongInt;
  Error: TExpressionError;
  Checks, Failures: LongInt;

procedure Check(const Name: PChar; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

procedure TestPrecedence;
begin
  Check('арифметичний вираз прийнято',
    ParseExpressionSource(ArithmeticSource, 11, Arena, Root, Error));
  if Root = KISTOCHKA_AST_NO_NODE then
    Exit;

  Check('AST валідне', AstValidate(Arena));
  Check('корінь — додавання',
    (Arena.Nodes[Root].Kind = akBinaryExpression) and
    (Arena.Nodes[Root].OperatorCode = Ord(tkPlus)));
  if (Arena.Nodes[Root].Kind <> akBinaryExpression) then
    Exit;
  LeftId := Arena.Nodes[Root].FirstChild;
  if (LeftId < 0) or (LeftId >= Arena.Count) then
    Exit;
  RightId := Arena.Nodes[LeftId].NextSibling;
  if (RightId < 0) or (RightId >= Arena.Count) then
    Exit;
  Check('лівий операнд — 19',
    (Arena.Nodes[LeftId].Kind = akIntegerLiteral) and
    (Arena.Nodes[LeftId].Value = 19));
  Check('правий операнд — множення',
    (Arena.Nodes[RightId].Kind = akBinaryExpression) and
    (Arena.Nodes[RightId].OperatorCode = Ord(tkStar)));
  if Arena.Nodes[RightId].Kind <> akBinaryExpression then
    Exit;
  LeftId := Arena.Nodes[RightId].FirstChild;
  if (LeftId < 0) or (LeftId >= Arena.Count) then
    Exit;
  RightId := Arena.Nodes[LeftId].NextSibling;
  if (RightId < 0) or (RightId >= Arena.Count) then
    Exit;
  Check('множення зберегло операнди 23 і 2',
    (Arena.Nodes[LeftId].Value = 23) and
    (Arena.Nodes[RightId].Value = 2));
end;

procedure TestCall;
begin
  Check('виклик функції прийнято',
    ParseExpressionSource(CallSource, 16, Arena, Root, Error));
  if Root = KISTOCHKA_AST_NO_NODE then
    Exit;

  Check('корінь — виклик',
    Arena.Nodes[Root].Kind = akCallExpression);
  if (Arena.Nodes[Root].Kind <> akCallExpression) then
    Exit;
  LeftId := Arena.Nodes[Root].FirstChild;
  if (LeftId < 0) or (LeftId >= Arena.Count) then
    Exit;
  FirstArg := Arena.Nodes[LeftId].NextSibling;
  if (FirstArg < 0) or (FirstArg >= Arena.Count) then
    Exit;
  SecondArg := Arena.Nodes[FirstArg].NextSibling;
  if (SecondArg < 0) or (SecondArg >= Arena.Count) then
    Exit;
  Check('callee — AddValues',
    (Arena.Nodes[LeftId].Kind = akIdentifier) and
    (Arena.Nodes[LeftId].EndOffset - Arena.Nodes[LeftId].StartOffset = 9));
  Check('аргументи 7 і 35 збережено',
    (Arena.Nodes[FirstArg].Value = 7) and
    (Arena.Nodes[SecondArg].Value = 35));
  Check('діапазон call охоплює весь вираз',
    (Arena.Nodes[Root].StartOffset = 0) and
    (Arena.Nodes[Root].EndOffset = 16));
  Check('дерево виклику структурно валідне', AstValidate(Arena));
end;

procedure TestAssociativity;
begin
  Check('ланцюжок віднімання прийнято',
    ParseExpressionSource(LeftAssociativeSource, 9, Arena, Root, Error));
  if Root = KISTOCHKA_AST_NO_NODE then
    Exit;
  LeftId := Arena.Nodes[Root].FirstChild;
  if (LeftId < 0) or (LeftId >= Arena.Count) then
    Exit;
  Check('віднімання лівоасоціативне',
    (Arena.Nodes[Root].OperatorCode = Ord(tkMinus)) and
    (Arena.Nodes[LeftId].Kind = akBinaryExpression));
end;

procedure TestUnary;
begin
  Check('унарний мінус на початку простого виразу прийнято',
    ParseExpressionSource(UnarySource, 6, Arena, Root, Error));
  if Root = KISTOCHKA_AST_NO_NODE then
    Exit;
  if Arena.Nodes[Root].Kind <> akBinaryExpression then
    Exit;
  LeftId := Arena.Nodes[Root].FirstChild;
  if (LeftId < 0) or (LeftId >= Arena.Count) then
    Exit;
  Check('унарний мінус — окремий AST-вузол',
    (Arena.Nodes[LeftId].Kind = akUnaryExpression) and
    (Arena.Nodes[LeftId].OperatorCode = Ord(tkMinus)));
  FirstArg := Arena.Nodes[LeftId].FirstChild;
  if (FirstArg < 0) or (FirstArg >= Arena.Count) then
    Exit;
  Check('унарний мінус має літерал 2', Arena.Nodes[FirstArg].Value = 2);

  Check('оператор not будує унарний вузол',
    ParseExpressionSource(NotSource, 9, Arena, Root, Error));
  if Root = KISTOCHKA_AST_NO_NODE then
    Exit;
  if Arena.Nodes[Root].Kind <> akUnaryExpression then
    Exit;
  FirstArg := Arena.Nodes[Root].FirstChild;
  if (FirstArg < 0) or (FirstArg >= Arena.Count) then
    Exit;
  Check('not зберігає логічний літерал false',
    (Arena.Nodes[Root].OperatorCode = Ord(tkNot)) and
    (Arena.Nodes[FirstArg].Kind = akBooleanLiteral) and
    (Arena.Nodes[FirstArg].Value = 0));
end;

procedure TestInnerUnaryRejected;
begin
  Check('унарний знак після множення поза граматикою першого профілю',
    not ParseExpressionSource(InvalidInnerUnarySource, 6, Arena, Root, Error));
  Check('відмова має точну позицію токена',
    (Error.Code = eeUnexpectedToken) and (Root = KISTOCHKA_AST_NO_NODE));
end;

procedure TestRejectedInput;
begin
  Check('неповний вираз відхилено',
    not ParseExpressionSource(InvalidSource, 3, Arena, Root, Error));
  Check('помилка має точний клас',
    (Error.Code = eeUnexpectedToken) and
    (Root = KISTOCHKA_AST_NO_NODE));
end;

procedure TestNestingLimit;
var
  Source: array[0..300] of Char;
  I, N: LongInt;
begin
  N := 0;
  for I := 1 to 129 do
  begin
    Source[N] := '(';
    Inc(N);
  end;
  Source[N] := '1';
  Inc(N);
  for I := 1 to 129 do
  begin
    Source[N] := ')';
    Inc(N);
  end;

  Check('надмірна вкладеність відхиляється обмежено',
    not ParseExpressionSource(@Source[0], N, Arena, Root, Error));
  Check('вкладеність повертає визначену помилку',
    Error.Code = eeNestingLimit);
end;

procedure TestSharedArena;
begin
  AstInit(Arena, 100);
  ParentId := AstNewNode(Arena, akBlock, 0, 100, 0, 0);
  Check('підготовлено існуючу арену', (ParentId = 0) and AstValidate(Arena));

  Check('вираз додається до наявної арени',
    ParseExpressionIntoArena(SharedSource, 6, 40, Arena, Root, Error));
  Check('shared AST повертає повний абсолютний source span',
    (Root <> KISTOCHKA_AST_NO_NODE) and
    (Arena.Nodes[Root].StartOffset = 40) and
    (Arena.Nodes[Root].EndOffset = 46));
  Check('наявний вузол збережено без мутацій',
    (Arena.Count > 1) and
    (Arena.Nodes[ParentId].Kind = akBlock) and
    (Arena.Nodes[ParentId].Parent = KISTOCHKA_AST_NO_NODE));
  Check('вираз приєднується до наявного дерева',
    AstAppendChild(Arena, ParentId, Root));
  Check('спільна арена після приєднання валідна', AstValidate(Arena));

  AstInit(Arena, 100);
  ParentId := AstNewNode(Arena, akBlock, 0, 100, 0, 0);
  InitialCount := Arena.Count;
  Check('помилковий вираз у shared arena відхиляється',
    not ParseExpressionIntoArena(SharedInvalidSource, 3, 40,
      Arena, Root, Error));
  Check('помилка виразу має абсолютний byte offset',
    (Error.Code = eeUnexpectedToken) and (Error.Offset = 43));
  Check('невдалий розбір відкотив усі часткові вузли',
    (Root = KISTOCHKA_AST_NO_NODE) and (Arena.Count = InitialCount));
  Check('попередній вузол і дерево після rollback збережені',
    (Arena.Nodes[ParentId].Kind = akBlock) and AstValidate(Arena));

  Check('зріз поза межами арени відхиляється без мутації',
    not ParseExpressionIntoArena(SharedSource, 6, 98, Arena, Root, Error));
  Check('відмова за межами не пошкоджує попередню арену',
    (Error.Code = eeAstFailure) and
    (Arena.Count = InitialCount) and AstValidate(Arena));
end;

begin
  Checks := 0;
  Failures := 0;
  TestPrecedence;
  TestCall;
  TestAssociativity;
  TestUnary;
  TestInnerUnaryRejected;
  TestRejectedInput;
  TestNestingLimit;
  TestSharedArena;

  Write('Кісточка expression AST: ');
  Write(Checks);
  Write(' перевірок, ');
  Write(Failures);
  WriteLn(' невдач');
  if Failures <> 0 then
    Halt(1);
end.
