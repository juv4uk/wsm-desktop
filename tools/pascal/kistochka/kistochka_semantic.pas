{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: перший семантичний прохід — збір оголошень із AST.

  Цей модуль:
    - створює кореневу область програми/модуля;
    - реєструє const/type/var, процедури, функції, параметри;
    - створює вкладені області процедур/функцій та записів;
    - реєструє поля записів і значення переліків;
    - відхиляє повторне оголошення в одній області.

  Перевірка використань і сумісності типів — окремі наступні проходи.
}
unit kistochka_semantic;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_ast, kistochka_lexer, kistochka_symbols;

type
  TSemanticErrorCode = (
    smeNone,
    smeInvalidSource,
    smeInvalidAst,
    smeBadDeclarationNode,
    smeScopeCreation,
    smeSymbolDeclaration,
    smeCorruptSymbols
  );

  TSemanticError = record
    Code: TSemanticErrorCode;
    SymbolError: TSymbolError;
    Offset: LongInt;
    NodeId: TAstNodeId;
  end;

function CollectAstSymbols(Source: PChar; SourceLength: LongInt;
  const Arena: TAstArena; var Table: TSymbolTable;
  out RootScope: TSymbolScopeId; var Error: TSemanticError): Boolean;

implementation

type
  TCollector = record
    Source: PChar;
    SourceLength: LongInt;
    Arena: ^TAstArena;
    Table: ^TSymbolTable;
    Error: TSemanticError;
    Failed: Boolean;
  end;

procedure SetFailure(var C: TCollector; Code: TSemanticErrorCode;
  NodeId: TAstNodeId; Offset: LongInt);
begin
  if C.Failed then
    Exit;
  C.Failed := True;
  C.Error.Code := Code;
  C.Error.SymbolError := C.Table^.Error;
  C.Error.NodeId := NodeId;
  C.Error.Offset := Offset;
end;

function ValidNode(const C: TCollector; NodeId: TAstNodeId): Boolean;
begin
  Result := (NodeId >= 0) and (NodeId < C.Arena^.Count);
end;

function DeclareIdentifier(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Kind: TSymbolKind): Boolean;
var
  Node: TAstNode;
  NameLength: LongInt;
  SymbolId: TSymbolId;
begin
  Result := False;
  if C.Failed then
    Exit;

  if not ValidNode(C, NodeId) then
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId, 0);
    Exit;
  end;

  Node := C.Arena^.Nodes[NodeId];
  if Node.Kind <> akIdentifier then
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId, Node.StartOffset);
    Exit;
  end;

  if (Node.StartOffset < 0) or
     (Node.EndOffset <= Node.StartOffset) or
     (Node.EndOffset > C.SourceLength) then
  begin
    SetFailure(C, smeInvalidSource, NodeId, Node.StartOffset);
    Exit;
  end;

  NameLength := Node.EndOffset - Node.StartOffset;
  Result := SymbolsDeclare(C.Table^, ScopeId,
    C.Source + Node.StartOffset, NameLength, Kind, Node.StartOffset,
    SymbolId);
  if not Result then
    SetFailure(C, smeSymbolDeclaration, NodeId, Node.StartOffset);
end;

procedure VisitNode(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; ParentKind: TAstNodeKind); forward;

procedure VisitChildren(var C: TCollector; ParentId: TAstNodeId;
  ScopeId: TSymbolScopeId; ParentKind: TAstNodeKind;
  FirstChild: TAstNodeId);
var
  ChildId, NextId: TAstNodeId;
  Steps: LongInt;
begin
  ChildId := FirstChild;
  Steps := 0;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) or (Steps >= C.Arena^.Count) then
    begin
      SetFailure(C, smeInvalidAst, ParentId, 0);
      Exit;
    end;

    NextId := C.Arena^.Nodes[ChildId].NextSibling;
    VisitNode(C, ChildId, ScopeId, ParentKind);
    ChildId := NextId;
    Steps := Steps + 1;
  end;
end;

procedure VisitDeclarationWithName(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Kind: TSymbolKind);
var
  NameId, NextId: TAstNodeId;
begin
  NameId := C.Arena^.Nodes[NodeId].FirstChild;
  if not ValidNode(C, NameId) then
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId,
      C.Arena^.Nodes[NodeId].StartOffset);
    Exit;
  end;

  if not DeclareIdentifier(C, NameId, ScopeId, Kind) then
    Exit;
  NextId := C.Arena^.Nodes[NameId].NextSibling;
  VisitChildren(C, NodeId, ScopeId, C.Arena^.Nodes[NodeId].Kind, NextId);
end;

procedure VisitVariableGroup(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Kind: TSymbolKind);
var
  ChildId, NextId: TAstNodeId;
  Steps: LongInt;
begin
  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  Steps := 0;

  { An identifier list comes first; the first non-identifier child is its type. }
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) or (Steps >= C.Arena^.Count) then
    begin
      SetFailure(C, smeInvalidAst, NodeId,
        C.Arena^.Nodes[NodeId].StartOffset);
      Exit;
    end;

    if C.Arena^.Nodes[ChildId].Kind <> akIdentifier then
      Break;

    NextId := C.Arena^.Nodes[ChildId].NextSibling;
    if not DeclareIdentifier(C, ChildId, ScopeId, Kind) then
      Exit;
    ChildId := NextId;
    Steps := Steps + 1;
  end;

  if Steps = 0 then
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId,
      C.Arena^.Nodes[NodeId].StartOffset);
    Exit;
  end;

  VisitChildren(C, NodeId, ScopeId, C.Arena^.Nodes[NodeId].Kind,
    ChildId);
end;

procedure VisitRoutine(var C: TCollector; NodeId: TAstNodeId;
  ParentScope: TSymbolScopeId);
var
  NameId, ChildId: TAstNodeId;
  RoutineScope: TSymbolScopeId;
  RoutineKind: TSymbolKind;
  RoutineNode: TAstNode;
  ResultSymbolId: TSymbolId;
begin
  RoutineNode := C.Arena^.Nodes[NodeId];
  NameId := RoutineNode.FirstChild;
  if not ValidNode(C, NameId) then
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId,
      RoutineNode.StartOffset);
    Exit;
  end;

  if RoutineNode.OperatorCode = Ord(tkFunction) then
    RoutineKind := skFunction
  else if RoutineNode.OperatorCode = Ord(tkProcedure) then
    RoutineKind := skProcedure
  else
  begin
    SetFailure(C, smeBadDeclarationNode, NodeId,
      RoutineNode.StartOffset);
    Exit;
  end;

  if not DeclareIdentifier(C, NameId, ParentScope, RoutineKind) then
    Exit;

  RoutineScope := SymbolsCreateScope(C.Table^, ParentScope);
  if RoutineScope = KISTOCHKA_NO_SCOPE then
  begin
    SetFailure(C, smeScopeCreation, NodeId, RoutineNode.StartOffset);
    Exit;
  end;

  { ObjFPC exposes the implicit Result variable inside a function body. }
  if RoutineKind = skFunction then
    if not SymbolsDeclare(C.Table^, RoutineScope, 'Result', 6,
      skVariable, C.Arena^.Nodes[NameId].StartOffset,
      ResultSymbolId) then
    begin
      SetFailure(C, smeSymbolDeclaration, NodeId,
        C.Arena^.Nodes[NameId].StartOffset);
      Exit;
    end;

  ChildId := C.Arena^.Nodes[NameId].NextSibling;
  VisitChildren(C, NodeId, RoutineScope, akRoutineDeclaration, ChildId);
end;

procedure VisitEnumeration(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId);
var
  ChildId, Steps: LongInt;
begin
  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  Steps := 0;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if (ChildId < 0) or (ChildId >= C.Arena^.Count) or
       (Steps >= C.Arena^.Count) then
    begin
      SetFailure(C, smeInvalidAst, NodeId,
        C.Arena^.Nodes[NodeId].StartOffset);
      Exit;
    end;

    if not DeclareIdentifier(C, ChildId, ScopeId, skEnumerationValue) then
      Exit;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
    Steps := Steps + 1;
  end;
end;

procedure VisitNode(var C: TCollector; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; ParentKind: TAstNodeKind);
var
  ChildScope: TSymbolScopeId;
  ChildId: TAstNodeId;
  Node: TAstNode;
begin
  if C.Failed then
    Exit;
  if not ValidNode(C, NodeId) then
  begin
    SetFailure(C, smeInvalidAst, NodeId, 0);
    Exit;
  end;

  Node := C.Arena^.Nodes[NodeId];
  case Node.Kind of
    akConstDeclaration:
      VisitDeclarationWithName(C, NodeId, ScopeId, skConstant);

    akTypeDeclaration:
      VisitDeclarationWithName(C, NodeId, ScopeId, skType);

    akVariableDeclaration:
      begin
        if ParentKind = akRecordType then
          VisitVariableGroup(C, NodeId, ScopeId, skField)
        else
          VisitVariableGroup(C, NodeId, ScopeId, skVariable);
      end;

    akParameter:
      VisitVariableGroup(C, NodeId, ScopeId, skParameter);

    akRoutineDeclaration:
      VisitRoutine(C, NodeId, ScopeId);

    akRecordType:
      begin
        ChildScope := SymbolsCreateScope(C.Table^, ScopeId);
        if ChildScope = KISTOCHKA_NO_SCOPE then
        begin
          SetFailure(C, smeScopeCreation, NodeId, Node.StartOffset);
          Exit;
        end;
        VisitChildren(C, NodeId, ChildScope, akRecordType,
          Node.FirstChild);
      end;

    akEnumerationType:
      VisitEnumeration(C, NodeId, ScopeId);

  else
    ChildId := Node.FirstChild;
    VisitChildren(C, NodeId, ScopeId, Node.Kind, ChildId);
  end;
end;

function CollectAstSymbols(Source: PChar; SourceLength: LongInt;
  const Arena: TAstArena; var Table: TSymbolTable;
  out RootScope: TSymbolScopeId; var Error: TSemanticError): Boolean;
var
  C: TCollector;
begin
  RootScope := KISTOCHKA_NO_SCOPE;
  Error.Code := smeNone;
  Error.SymbolError := seNone;
  Error.Offset := 0;
  Error.NodeId := KISTOCHKA_AST_NO_NODE;

  SymbolsInit(Table);
  if (SourceLength < 0) or
     ((SourceLength > 0) and (Source = nil)) then
  begin
    Error.Code := smeInvalidSource;
    Exit(False);
  end;

  if not AstValidate(Arena) or (Arena.SourceLength <> SourceLength) then
  begin
    Error.Code := smeInvalidAst;
    Exit(False);
  end;

  C.Source := Source;
  C.SourceLength := SourceLength;
  C.Arena := @Arena;
  C.Table := @Table;
  C.Failed := False;
  C.Error := Error;

  RootScope := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  if RootScope = KISTOCHKA_NO_SCOPE then
  begin
    Error.Code := smeScopeCreation;
    Error.SymbolError := Table.Error;
    Exit(False);
  end;

  if (Arena.Count = 0) or (Arena.Nodes[0].Parent <> KISTOCHKA_AST_NO_NODE) then
  begin
    SetFailure(C, smeInvalidAst, 0, 0);
  end
  else
    VisitNode(C, 0, RootScope, akEmptyStatement);

  if not C.Failed and not SymbolsValidate(Table) then
    SetFailure(C, smeCorruptSymbols, KISTOCHKA_AST_NO_NODE, 0);

  Error := C.Error;
  Result := not C.Failed;
end;

end.
