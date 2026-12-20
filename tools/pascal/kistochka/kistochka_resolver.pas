{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  К╕сточка: перший прох╕д збирання таблиц╕ символ╕в з AST.

  Прох╕д ре╓стру╓ const/type/var/routine/parameter/field/enum declarations,
  створю╓ вкладен╕ scopes ╕ виявля╓ дубл╕кати в межах одн╕╓╖ област╕.
  В╕н поки не перев╕ря╓ використання ╕мен у виразах ╕ не тип╕зу╓ ╖х.
}
unit kistochka_resolver;

{$mode fpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}

interface

uses
  kistochka_ast, kistochka_symbols, kistochka_lexer;

type
  TResolveErrorCode = (
    reNone,
    reBadSource,
    reBadAst,
    reWrongRoot,
    reSymbolFailure
  );

  TResolveError = record
    Code: TResolveErrorCode;
    SymbolError: TSymbolError;
    NodeId: TAstNodeId;
    ScopeId: TSymbolScopeId;
    ExistingSymbolId: TSymbolId;
  end;

procedure ClearResolvedBindings(var Arena: TAstArena);

function BuildSymbolTableFromAst(var Arena: TAstArena;
  Source: PChar; SourceLength: LongInt;
  var Table: TSymbolTable; var RootScope: TSymbolScopeId;
  var Error: TResolveError): Boolean;

implementation

procedure ClearResolvedBindings(var Arena: TAstArena);
var
  I, Limit: LongInt;
begin
  Limit := Arena.Count;
  if Limit < 0 then
    Exit;
  if Limit > KISTOCHKA_AST_MAX_NODES then
    Limit := KISTOCHKA_AST_MAX_NODES;
  for I := 0 to Limit - 1 do
    if Arena.Nodes[I].Kind = akIdentifier then
      Arena.Nodes[I].ResolvedSymbolId := KISTOCHKA_AST_NO_RESOLVED_SYMBOL;
end;

type
  PAstArena = ^TAstArena;
  PSymbolTable = ^TSymbolTable;

  TResolver = record
    Arena: PAstArena;
    Table: PSymbolTable;
    Source: PChar;
    SourceLength: LongInt;
    Error: TResolveError;
    Failed: Boolean;
  end;

procedure SetResolveFailure(var R: TResolver;
  Code: TResolveErrorCode; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; SymbolError: TSymbolError);
begin
  if R.Failed then
    Exit;
  R.Failed := True;
  R.Error.Code := Code;
  R.Error.SymbolError := SymbolError;
  R.Error.NodeId := NodeId;
  R.Error.ScopeId := ScopeId;
  R.Error.ExistingSymbolId := KISTOCHKA_NO_SYMBOL;
end;

function IsValidNode(const Arena: TAstArena;
  NodeId: TAstNodeId): Boolean;
begin
  IsValidNode := (NodeId >= 0) and (NodeId < Arena.Count);
end;

function FirstChildOfKind(const Arena: TAstArena; ParentId: TAstNodeId;
  Kind: TAstNodeKind): TAstNodeId;
var
  Current: TAstNodeId;
  Steps: LongInt;
begin
  FirstChildOfKind := KISTOCHKA_AST_NO_NODE;
  if not IsValidNode(Arena, ParentId) then
    Exit;
  Current := Arena.Nodes[ParentId].FirstChild;
  Steps := 0;
  while Current <> KISTOCHKA_AST_NO_NODE do
  begin
    if not IsValidNode(Arena, Current) or (Steps >= Arena.Count) then
      Exit;
    if Arena.Nodes[Current].Kind = Kind then
    begin
      FirstChildOfKind := Current;
      Exit;
    end;
    Current := Arena.Nodes[Current].NextSibling;
    Inc(Steps);
  end;
end;

function HasDirectChildKind(const Arena: TAstArena;
  ParentId: TAstNodeId; Kind: TAstNodeKind): Boolean;
begin
  HasDirectChildKind := FirstChildOfKind(Arena, ParentId, Kind) <>
    KISTOCHKA_AST_NO_NODE;
end;

procedure DeclareIdentifierNode(var R: TResolver;
  IdentifierId: TAstNodeId; ScopeId: TSymbolScopeId;
  Kind: TSymbolKind; IsRoutineDefinition: Boolean);
var
  Node: TAstNode;
  ExistingId, NewId: TSymbolId;
  Existing: TSymbol;
  NameOffset, NameLength: LongInt;
begin
  if R.Failed then
    Exit;
  if not IsValidNode(R.Arena^, IdentifierId) or
     (R.Arena^.Nodes[IdentifierId].Kind <> akIdentifier) then
  begin
    SetResolveFailure(R, reBadAst, IdentifierId, ScopeId, seCorruptTable);
    Exit;
  end;

  Node := R.Arena^.Nodes[IdentifierId];
  NameLength := Node.EndOffset - Node.StartOffset;
  if (Node.StartOffset < 0) or (NameLength <= 0) or
     (Node.EndOffset > R.SourceLength) or (R.Source = nil) then
  begin
    SetResolveFailure(R, reBadAst, IdentifierId, ScopeId, seBadNameSpan);
    Exit;
  end;
  NameOffset := Node.StartOffset;

  ExistingId := SymbolsLookupLocal(R.Table^, ScopeId,
    NameOffset, NameLength);
  if ExistingId <> KISTOCHKA_NO_SYMBOL then
  begin
    if (Kind in [skProcedure, skFunction]) and
       (not IsRoutineDefinition) then
    begin
      SetResolveFailure(R, reSymbolFailure, IdentifierId, ScopeId,
        seDuplicateName);
      R.Error.ExistingSymbolId := ExistingId;
      Exit;
    end;

    if (Kind in [skProcedure, skFunction]) and
       SymbolsGet(R.Table^, ExistingId, Existing) and
       (Existing.Kind = Kind) and (not Existing.HasDefinition) and
       IsRoutineDefinition then
    begin
      if not SymbolsMarkDefined(R.Table^, ExistingId) then
      begin
        SetResolveFailure(R, reSymbolFailure, IdentifierId, ScopeId,
          R.Table^.Error);
        R.Error.ExistingSymbolId := ExistingId;
      end
      else
        R.Arena^.Nodes[IdentifierId].ResolvedSymbolId := ExistingId;
      Exit;
    end;

    SetResolveFailure(R, reSymbolFailure, IdentifierId, ScopeId,
      seDuplicateName);
    R.Error.ExistingSymbolId := ExistingId;
    Exit;
  end;

  if not SymbolsDeclare(R.Table^, ScopeId, NameOffset, NameLength,
    Kind, Node.StartOffset, NewId) then
  begin
    SetResolveFailure(R, reSymbolFailure, IdentifierId, ScopeId,
      R.Table^.Error);
    Exit;
  end;

  if IsRoutineDefinition then
    if not SymbolsMarkDefined(R.Table^, NewId) then
    begin
      SetResolveFailure(R, reSymbolFailure, IdentifierId, ScopeId,
        R.Table^.Error);
      Exit;
    end;
  R.Arena^.Nodes[IdentifierId].ResolvedSymbolId := NewId;
end;

procedure VisitNode(var R: TResolver; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Depth: LongInt); forward;

procedure VisitChildren(var R: TResolver; ParentId: TAstNodeId;
  ScopeId: TSymbolScopeId; Depth: LongInt;
  SkipFirstChild: Boolean);
var
  Current: TAstNodeId;
  Steps: LongInt;
begin
  if R.Failed then
    Exit;
  if not IsValidNode(R.Arena^, ParentId) then
  begin
    SetResolveFailure(R, reBadAst, ParentId, ScopeId, seCorruptTable);
    Exit;
  end;

  Current := R.Arena^.Nodes[ParentId].FirstChild;
  if SkipFirstChild and (Current <> KISTOCHKA_AST_NO_NODE) then
    Current := R.Arena^.Nodes[Current].NextSibling;

  Steps := 0;
  while Current <> KISTOCHKA_AST_NO_NODE do
  begin
    if not IsValidNode(R.Arena^, Current) or (Steps >= R.Arena^.Count) then
    begin
      SetResolveFailure(R, reBadAst, Current, ScopeId, seCorruptTable);
      Exit;
    end;
    VisitNode(R, Current, ScopeId, Depth + 1);
    if R.Failed then
      Exit;
    Current := R.Arena^.Nodes[Current].NextSibling;
    Inc(Steps);
  end;
end;

procedure VisitIdentifierRun(var R: TResolver; ParentId: TAstNodeId;
  ScopeId: TSymbolScopeId; Kind: TSymbolKind;
  var FirstNonIdentifier: TAstNodeId);
var
  Current: TAstNodeId;
  Steps: LongInt;
begin
  FirstNonIdentifier := KISTOCHKA_AST_NO_NODE;
  if R.Failed or not IsValidNode(R.Arena^, ParentId) then
    Exit;

  Current := R.Arena^.Nodes[ParentId].FirstChild;
  Steps := 0;
  while Current <> KISTOCHKA_AST_NO_NODE do
  begin
    if not IsValidNode(R.Arena^, Current) or (Steps >= R.Arena^.Count) then
    begin
      SetResolveFailure(R, reBadAst, Current, ScopeId, seCorruptTable);
      Exit;
    end;
    if R.Arena^.Nodes[Current].Kind <> akIdentifier then
      Break;
    DeclareIdentifierNode(R, Current, ScopeId, Kind, False);
    if R.Failed then
      Exit;
    Current := R.Arena^.Nodes[Current].NextSibling;
    Inc(Steps);
  end;
  FirstNonIdentifier := Current;
end;

procedure VisitNode(var R: TResolver; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Depth: LongInt);
var
  NodeKind, ParentKind: TAstNodeKind;
  ChildId, FirstNonIdentifier, NameId: TAstNodeId;
  ChildScope: TSymbolScopeId;
  RoutineKind: TSymbolKind;
  HasBody: Boolean;
begin
  if R.Failed then
    Exit;
  { AST nesting is bounded by the arena, not by the number of lexical scopes.
    Compound statements and expression wrappers add nodes without opening scopes. }
  if Depth > R.Arena^.Count then
  begin
    SetResolveFailure(R, reBadAst, NodeId, ScopeId, seCorruptTable);
    Exit;
  end;
  if not IsValidNode(R.Arena^, NodeId) then
  begin
    SetResolveFailure(R, reBadAst, NodeId, ScopeId, seCorruptTable);
    Exit;
  end;

  NodeKind := R.Arena^.Nodes[NodeId].Kind;
  case NodeKind of
    akConstDeclaration:
      begin
        NameId := R.Arena^.Nodes[NodeId].FirstChild;
        DeclareIdentifierNode(R, NameId, ScopeId, skConstant, False);
      end;

    akTypeDeclaration:
      begin
        NameId := R.Arena^.Nodes[NodeId].FirstChild;
        DeclareIdentifierNode(R, NameId, ScopeId, skType, False);
        VisitChildren(R, NodeId, ScopeId, Depth, True);
      end;

    akVariableDeclaration:
      begin
        ParentKind := akVarSection;
        if IsValidNode(R.Arena^, R.Arena^.Nodes[NodeId].Parent) then
          ParentKind := R.Arena^.Nodes[
            R.Arena^.Nodes[NodeId].Parent].Kind;
        if ParentKind = akRecordType then
          VisitIdentifierRun(R, NodeId, ScopeId, skField,
            FirstNonIdentifier)
        else
          VisitIdentifierRun(R, NodeId, ScopeId, skVariable,
            FirstNonIdentifier);

        ChildId := FirstNonIdentifier;
        while (ChildId <> KISTOCHKA_AST_NO_NODE) and not R.Failed do
        begin
          VisitNode(R, ChildId, ScopeId, Depth + 1);
          ChildId := R.Arena^.Nodes[ChildId].NextSibling;
        end;
      end;

    akParameter:
      begin
        VisitIdentifierRun(R, NodeId, ScopeId, skParameter,
          FirstNonIdentifier);
        ChildId := FirstNonIdentifier;
        while (ChildId <> KISTOCHKA_AST_NO_NODE) and not R.Failed do
        begin
          VisitNode(R, ChildId, ScopeId, Depth + 1);
          ChildId := R.Arena^.Nodes[ChildId].NextSibling;
        end;
      end;

    akRoutineDeclaration:
      begin
        NameId := R.Arena^.Nodes[NodeId].FirstChild;
        HasBody := HasDirectChildKind(R.Arena^, NodeId,
          akCompoundStatement);
        if R.Arena^.Nodes[NodeId].OperatorCode = Ord(tkFunction) then
          RoutineKind := skFunction
        else
          RoutineKind := skProcedure;
        DeclareIdentifierNode(R, NameId, ScopeId, RoutineKind, HasBody);
        if R.Failed then
          Exit;

        ChildScope := SymbolsCreateScope(R.Table^, ScopeId);
        if ChildScope = KISTOCHKA_NO_SCOPE then
        begin
          SetResolveFailure(R, reSymbolFailure, NodeId, ScopeId,
            R.Table^.Error);
          Exit;
        end;

        VisitChildren(R, NodeId, ChildScope, Depth, True);
      end;

    akRecordType:
      begin
        ChildScope := SymbolsCreateScope(R.Table^, ScopeId);
        if ChildScope = KISTOCHKA_NO_SCOPE then
        begin
          SetResolveFailure(R, reSymbolFailure, NodeId, ScopeId,
            R.Table^.Error);
          Exit;
        end;
        VisitChildren(R, NodeId, ChildScope, Depth, False);
      end;

    akEnumerationType:
      begin
        ChildId := R.Arena^.Nodes[NodeId].FirstChild;
        while (ChildId <> KISTOCHKA_AST_NO_NODE) and not R.Failed do
        begin
          if R.Arena^.Nodes[ChildId].Kind = akIdentifier then
            DeclareIdentifierNode(R, ChildId, ScopeId,
              skEnumerationValue, False);
          ChildId := R.Arena^.Nodes[ChildId].NextSibling;
        end;
      end;

    akIdentifier:
      Exit;

  else
    VisitChildren(R, NodeId, ScopeId, Depth, False);
  end;
end;

function BuildSymbolTableFromAst(var Arena: TAstArena;
  Source: PChar; SourceLength: LongInt;
  var Table: TSymbolTable; var RootScope: TSymbolScopeId;
  var Error: TResolveError): Boolean;
var
  R: TResolver;
begin
  ClearResolvedBindings(Arena);
  RootScope := KISTOCHKA_NO_SCOPE;
  Error.Code := reNone;
  Error.SymbolError := seNone;
  Error.NodeId := KISTOCHKA_AST_NO_NODE;
  Error.ScopeId := KISTOCHKA_NO_SCOPE;
  Error.ExistingSymbolId := KISTOCHKA_NO_SYMBOL;

  SymbolsInit(Table, Source, SourceLength);
  if (SourceLength < 0) or
     (SourceLength <> Arena.SourceLength) or
     ((SourceLength > 0) and (Source = nil)) then
  begin
    Error.Code := reBadSource;
    Error.SymbolError := seBadNameSpan;
    BuildSymbolTableFromAst := False;
    Exit;
  end;

  if not AstValidate(Arena) or (Arena.Count = 0) then
  begin
    Error.Code := reBadAst;
    Error.SymbolError := seCorruptTable;
    BuildSymbolTableFromAst := False;
    Exit;
  end;

  if not (Arena.Nodes[0].Kind in [akProgram, akUnit]) or
     (Arena.Nodes[0].Parent <> KISTOCHKA_AST_NO_NODE) then
  begin
    Error.Code := reWrongRoot;
    Error.SymbolError := seCorruptTable;
    BuildSymbolTableFromAst := False;
    Exit;
  end;

  R.Arena := @Arena;
  R.Table := @Table;
  R.Source := Source;
  R.SourceLength := SourceLength;
  R.Failed := False;
  R.Error := Error;

  RootScope := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  if RootScope = KISTOCHKA_NO_SCOPE then
  begin
    Error.Code := reSymbolFailure;
    Error.SymbolError := Table.Error;
    BuildSymbolTableFromAst := False;
    Exit;
  end;

  VisitChildren(R, 0, RootScope, 0, False);
  if not R.Failed and not SymbolsValidate(Table) then
    SetResolveFailure(R, reSymbolFailure, 0, RootScope, seCorruptTable);

  Error := R.Error;
  BuildSymbolTableFromAst := not R.Failed;
  if not BuildSymbolTableFromAst then
  begin
    RootScope := KISTOCHKA_NO_SCOPE;
    ClearResolvedBindings(Arena);
    SymbolsInit(Table, Source, SourceLength);
  end;
end;

end.
