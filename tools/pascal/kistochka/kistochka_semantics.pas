{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: два семантичні проходи — збір оголошень і зв'язування імен.

  Перший прохід збирає декларації та області: унікальність імен у межах scope,
  затінення, поля записів, типи декларацій, відомі назви типів і пару
  interface declaration -> implementation definition.

  Другий прохід прив'язує використання ідентифікаторів до symbol ID в AST,
  відхиляє невідомі імена та виклики змінних/констант замість підпрограм.
  System intrinsics мають окрему позначку, а не фальшиві записи таблиці.

  Це ще НЕ повна система типів: не перевіряються типи операндів,
  присвоювань і аргументів виклику, доступність полів, константне обчислення
  чи сумісність усіх виразів.
}
unit kistochka_semantics;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_ast, kistochka_symbols;

type
  TSemanticErrorCode = (
    semNone,
    semBadAst,
    semBadNameSpan,
    semDuplicateDeclaration,
    semSymbolTable,
    semScopeCapacity,
    semNestingTooDeep,
    semRoutineKindMismatch,
    semUnknownType,
    semTypeMismatch,
    semUnknownIdentifier,
    semNotCallable,
    semRoutineMissingImplementation,
    semNotAssignable,
    semOperatorTypeMismatch,
    semAssignmentTypeMismatch,
    semConditionTypeMismatch
  );

  TSemanticError = record
    Code: TSemanticErrorCode;
    SymbolError: TSymbolError;
    SymbolId: TSymbolId;
    NodeId: TAstNodeId;
    Offset: LongInt;
  end;

function AnalyzeDeclarations(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; RootId: TAstNodeId;
  var Table: TSymbolTable; out Error: TSemanticError): Boolean;

implementation

uses
  kistochka_lexer;

const
  MaxSemanticDepth = 128;

type
  TSemanticContext = record
    Source: PChar;
    SourceLength: LongInt;
    Arena: ^TAstArena;
    Table: ^TSymbolTable;
    Error: TSemanticError;
    Failed: Boolean;
    RoutineScopes: array[0..KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1]
      of TSymbolScopeId;
    NodeScopes: array[0..KISTOCHKA_AST_MAX_NODES - 1]
      of TSymbolScopeId;
  end;

procedure SetFailure(var C: TSemanticContext;
  Code: TSemanticErrorCode; NodeId: TAstNodeId;
  Offset: LongInt; SymbolError: TSymbolError);
begin
  if C.Failed then
    Exit;
  C.Failed := True;
  C.Error.Code := Code;
  C.Error.SymbolError := SymbolError;
  C.Error.SymbolId := KISTOCHKA_NO_SYMBOL;
  C.Error.NodeId := NodeId;
  C.Error.Offset := Offset;
end;

function ValidNode(const C: TSemanticContext;
  NodeId: TAstNodeId): Boolean;
begin
  Result := (NodeId >= 0) and (NodeId < C.Arena^.Count);
end;

function FirstIdentifierChild(const C: TSemanticContext;
  ParentId: TAstNodeId): TAstNodeId;
var
  ChildId: TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if not ValidNode(C, ParentId) then
    Exit;
  ChildId := C.Arena^.Nodes[ParentId].FirstChild;
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    if not ValidNode(C, ChildId) then
      Exit;
    if C.Arena^.Nodes[ChildId].Kind = akIdentifier then
    begin
      Result := ChildId;
      Exit;
    end;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
  end;
end;

function DirectChildHasKind(const C: TSemanticContext;
  ParentId: TAstNodeId; Kind: TAstNodeKind): Boolean;
var
  ChildId: TAstNodeId;
begin
  Result := False;
  if not ValidNode(C, ParentId) then
    Exit;
  ChildId := C.Arena^.Nodes[ParentId].FirstChild;
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    if not ValidNode(C, ChildId) then
      Exit;
    if C.Arena^.Nodes[ChildId].Kind = Kind then
    begin
      Result := True;
      Exit;
    end;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
  end;
end;

function DeclareIdentifier(var C: TSemanticContext;
  ScopeId: TSymbolScopeId; IdentifierId: TAstNodeId;
  Kind: TSymbolKind; out SymbolId: TSymbolId): Boolean;
var
  StartOffset, EndOffset, NameLength: LongInt;
begin
  Result := False;
  SymbolId := KISTOCHKA_NO_SYMBOL;
  if C.Failed then
    Exit;

  if not ValidNode(C, IdentifierId) or
     (C.Arena^.Nodes[IdentifierId].Kind <> akIdentifier) then
  begin
    SetFailure(C, semBadAst, IdentifierId, 0, seCorruptTable);
    Exit;
  end;

  StartOffset := C.Arena^.Nodes[IdentifierId].StartOffset;
  EndOffset := C.Arena^.Nodes[IdentifierId].EndOffset;
  NameLength := EndOffset - StartOffset;
  if (StartOffset < 0) or (NameLength <= 0) or
     (StartOffset > C.SourceLength) or
     (NameLength > C.SourceLength - StartOffset) or
     (EndOffset > C.SourceLength) then
  begin
    SetFailure(C, semBadNameSpan, IdentifierId, StartOffset,
      seBadNameSpan);
    Exit;
  end;

  if SymbolsLookupLocal(C.Table^, ScopeId, StartOffset,
    NameLength) <> KISTOCHKA_NO_SYMBOL then
  begin
    SetFailure(C, semDuplicateDeclaration, IdentifierId,
      StartOffset, seDuplicateName);
    Exit;
  end;

  if not SymbolsDeclare(C.Table^, ScopeId, StartOffset,
    NameLength, Kind, StartOffset, SymbolId) then
  begin
    SetFailure(C, semSymbolTable, IdentifierId, StartOffset,
      C.Table^.Error);
    Exit;
  end;

  Result := True;
end;

function IsTypeNode(Kind: TAstNodeKind): Boolean;
begin
  Result := Kind in [akNamedType, akPointerType, akArrayType,
    akRecordType, akEnumerationType];
end;

function FindDirectTypeNode(const C: TSemanticContext;
  ParentId: TAstNodeId): TAstNodeId;
var
  ChildId: TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if not ValidNode(C, ParentId) then
    Exit;
  ChildId := C.Arena^.Nodes[ParentId].FirstChild;
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    if not ValidNode(C, ChildId) then
      Exit;
    if IsTypeNode(C.Arena^.Nodes[ChildId].Kind) then
    begin
      Result := ChildId;
      Exit;
    end;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
  end;
end;

function MatchesAsciiName(Source: PChar; Offset, NameLength: LongInt;
  Name: PChar): Boolean;
var
  I: LongInt;
  A, B: Char;
begin
  Result := False;
  if (Source = nil) or (Name = nil) or (Offset < 0) or
     (NameLength <= 0) then
    Exit;
  I := 0;
  while Name[I] <> #0 do
    Inc(I);
  if I <> NameLength then
    Exit;
  for I := 0 to NameLength - 1 do
  begin
    A := Source[Offset + I];
    B := Name[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function SetSymbolTypeFromNode(var C: TSemanticContext;
  SymbolId: TSymbolId; TypeNodeId: TAstNodeId;
  ScopeId: TSymbolScopeId): Boolean;
var
  TypeKind: TSymbolTypeKind;
  TypeSymbolId: TSymbolId;
  NameNodeId: TAstNodeId;
  NameOffset, NameLength: LongInt;
  ExistingType: TSymbol;
begin
  Result := False;
  if C.Failed or not ValidNode(C, TypeNodeId) then
    Exit;

  TypeKind := stUnknown;
  TypeSymbolId := KISTOCHKA_NO_SYMBOL;
  case C.Arena^.Nodes[TypeNodeId].Kind of
    akPointerType: TypeKind := stPointer;
    akArrayType: TypeKind := stArray;
    akRecordType: TypeKind := stRecord;
    akEnumerationType: TypeKind := stEnumeration;
    akNamedType:
      begin
        NameNodeId := C.Arena^.Nodes[TypeNodeId].FirstChild;
        if NameNodeId <> KISTOCHKA_AST_NO_NODE then
        begin
          if not ValidNode(C, NameNodeId) or
             (C.Arena^.Nodes[NameNodeId].Kind <> akIdentifier) then
          begin
            SetFailure(C, semBadAst, TypeNodeId,
              C.Arena^.Nodes[TypeNodeId].StartOffset, seCorruptTable);
            Exit;
          end;
          NameOffset := C.Arena^.Nodes[NameNodeId].StartOffset;
          NameLength := C.Arena^.Nodes[NameNodeId].EndOffset - NameOffset;
          TypeSymbolId := SymbolsLookup(C.Table^, ScopeId,
            NameOffset, NameLength);
          if TypeSymbolId = KISTOCHKA_NO_SYMBOL then
          begin
            { PByte is a predefined Free Pascal System pointer alias. It is
              not declared in the source unit, but remains part of ObjFPC. }
            if MatchesAsciiName(C.Source, NameOffset, NameLength, 'PByte') then
              TypeKind := stPointer
            else
            begin
              SetFailure(C, semUnknownType, NameNodeId, NameOffset, seBadType);
              Exit;
            end;
          end
          else
            TypeKind := stNamed;
        end
        else
          case C.Arena^.Nodes[TypeNodeId].OperatorCode of
            Ord(tkByte): TypeKind := stByte;
            Ord(tkWord): TypeKind := stWord;
            Ord(tkLongWord): TypeKind := stLongWord;
            Ord(tkQWord): TypeKind := stQWord;
            Ord(tkLongInt): TypeKind := stLongInt;
            Ord(tkInt64): TypeKind := stInt64;
            Ord(tkBoolean): TypeKind := stBoolean;
            Ord(tkChar): TypeKind := stChar;
            Ord(tkPointer): TypeKind := stPointer;
            Ord(tkPtrUInt): TypeKind := stPtrUInt;
          else
            SetFailure(C, semBadAst, TypeNodeId,
              C.Arena^.Nodes[TypeNodeId].StartOffset, seBadType);
            Exit;
          end;
      end;
  else
    SetFailure(C, semBadAst, TypeNodeId,
      C.Arena^.Nodes[TypeNodeId].StartOffset, seBadType);
    Exit;
  end;

  if TypeKind = stNamed then
  begin
    if not SymbolsGet(C.Table^, TypeSymbolId, ExistingType) then
    begin
      SetFailure(C, semBadAst, TypeNodeId,
        C.Arena^.Nodes[TypeNodeId].StartOffset, seCorruptTable);
      Exit;
    end;
    if ExistingType.Kind <> skType then
    begin
      SetFailure(C, semUnknownType, TypeNodeId,
        C.Arena^.Nodes[TypeNodeId].StartOffset, seBadType);
      Exit;
    end;
  end;

  if not SymbolsGet(C.Table^, SymbolId, ExistingType) then
  begin
    SetFailure(C, semBadAst, TypeNodeId,
      C.Arena^.Nodes[TypeNodeId].StartOffset, seCorruptTable);
    Exit;
  end;
  if ExistingType.TypeKind <> stUnknown then
  begin
    if (ExistingType.TypeKind <> TypeKind) or
       (ExistingType.TypeSymbolId <> TypeSymbolId) then
    begin
      SetFailure(C, semTypeMismatch, TypeNodeId,
        C.Arena^.Nodes[TypeNodeId].StartOffset, seBadType);
      Exit;
    end;
    Result := True;
    Exit;
  end;

  if not SymbolsSetType(C.Table^, SymbolId, TypeKind, TypeSymbolId) then
  begin
    SetFailure(C, semSymbolTable, TypeNodeId,
      C.Arena^.Nodes[TypeNodeId].StartOffset, C.Table^.Error);
    Exit;
  end;
  Result := True;
end;

procedure BindDeclarationType(var C: TSemanticContext;
  NodeId: TAstNodeId; ScopeId: TSymbolScopeId);
var
  TypeNodeId, ChildId: TAstNodeId;
  SymbolId: TSymbolId;
  NameOffset, NameLength: LongInt;
begin
  if C.Failed then
    Exit;
  TypeNodeId := FindDirectTypeNode(C, NodeId);
  if TypeNodeId = KISTOCHKA_AST_NO_NODE then
    Exit;

  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) then
    begin
      SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
      Exit;
    end;
    if C.Arena^.Nodes[ChildId].Kind = akIdentifier then
    begin
      NameOffset := C.Arena^.Nodes[ChildId].StartOffset;
      NameLength := C.Arena^.Nodes[ChildId].EndOffset - NameOffset;
      SymbolId := SymbolsLookupLocal(C.Table^, ScopeId,
        NameOffset, NameLength);
      if SymbolId = KISTOCHKA_NO_SYMBOL then
      begin
        SetFailure(C, semBadAst, ChildId, NameOffset, seCorruptTable);
        Exit;
      end;
      if not SetSymbolTypeFromNode(C, SymbolId, TypeNodeId, ScopeId) then
        Exit;
    end;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
  end;
end;

procedure AnalyzeNode(var C: TSemanticContext; NodeId,
  ParentId: TAstNodeId; ScopeId: TSymbolScopeId; Depth: LongInt); forward;

procedure AnalyzeChildren(var C: TSemanticContext; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Depth: LongInt; SkipId: TAstNodeId);
var
  ChildId, NextId: TAstNodeId;
begin
  if C.Failed or not ValidNode(C, NodeId) then
    Exit;
  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) then
    begin
      SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
      Exit;
    end;
    NextId := C.Arena^.Nodes[ChildId].NextSibling;
    if ChildId <> SkipId then
      AnalyzeNode(C, ChildId, NodeId, ScopeId, Depth + 1);
    ChildId := NextId;
  end;
end;

procedure AnalyzeDeclarationList(var C: TSemanticContext;
  NodeId: TAstNodeId; ScopeId: TSymbolScopeId; Kind: TSymbolKind);
var
  ChildId, SymbolId: TAstNodeId;
  DummySymbolId: TSymbolId;
begin
  if C.Failed or not ValidNode(C, NodeId) then
    Exit;
  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) then
    begin
      SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
      Exit;
    end;
    if C.Arena^.Nodes[ChildId].Kind = akIdentifier then
      if not DeclareIdentifier(C, ScopeId, ChildId, Kind,
        DummySymbolId) then
        Exit;
    ChildId := C.Arena^.Nodes[ChildId].NextSibling;
  end;
end;

procedure AnalyzeRoutine(var C: TSemanticContext; NodeId: TAstNodeId;
  ScopeId: TSymbolScopeId; Depth: LongInt);
var
  NameId, ChildId, ExistingId, NewId: TAstNodeId;
  DummyId: TSymbolId;
  RoutineSymbolId: TSymbolId;
  RoutineScope: TSymbolScopeId;
  ExpectedKind: TSymbolKind;
  Existing: TSymbol;
  HasBody, WasExisting: Boolean;
begin
  if C.Failed then
    Exit;
  NameId := FirstIdentifierChild(C, NodeId);
  if NameId = KISTOCHKA_AST_NO_NODE then
  begin
    SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
    Exit;
  end;

  if C.Arena^.Nodes[NodeId].OperatorCode = Ord(tkProcedure) then
    ExpectedKind := skProcedure
  else if C.Arena^.Nodes[NodeId].OperatorCode = Ord(tkFunction) then
    ExpectedKind := skFunction
  else
  begin
    SetFailure(C, semRoutineKindMismatch, NodeId,
      C.Arena^.Nodes[NameId].StartOffset, seNotRoutine);
    Exit;
  end;

  HasBody := DirectChildHasKind(C, NodeId, akCompoundStatement);
  ExistingId := SymbolsLookupLocal(C.Table^, ScopeId,
    C.Arena^.Nodes[NameId].StartOffset,
    C.Arena^.Nodes[NameId].EndOffset -
      C.Arena^.Nodes[NameId].StartOffset);
  WasExisting := ExistingId <> KISTOCHKA_NO_SYMBOL;

  if WasExisting then
  begin
    if not SymbolsGet(C.Table^, ExistingId, Existing) or
       (Existing.Kind <> ExpectedKind) then
    begin
      SetFailure(C, semRoutineKindMismatch, NameId,
        C.Arena^.Nodes[NameId].StartOffset, seDuplicateName);
      Exit;
    end;
    RoutineSymbolId := ExistingId;
    if HasBody then
    begin
      if Existing.HasDefinition then
      begin
        SetFailure(C, semDuplicateDeclaration, NameId,
          C.Arena^.Nodes[NameId].StartOffset, seDuplicateName);
        Exit;
      end;
      if not SymbolsMarkDefined(C.Table^, RoutineSymbolId) then
      begin
        SetFailure(C, semSymbolTable, NameId,
          C.Arena^.Nodes[NameId].StartOffset, C.Table^.Error);
        Exit;
      end;
    end
    else
    begin
      SetFailure(C, semDuplicateDeclaration, NameId,
        C.Arena^.Nodes[NameId].StartOffset, seDuplicateName);
      Exit;
    end;
  end
  else
  begin
    if not DeclareIdentifier(C, ScopeId, NameId, ExpectedKind,
      RoutineSymbolId) then
      Exit;
    if HasBody and not SymbolsMarkDefined(C.Table^, RoutineSymbolId) then
    begin
      SetFailure(C, semSymbolTable, NameId,
        C.Arena^.Nodes[NameId].StartOffset, C.Table^.Error);
      Exit;
    end;
  end;

  if RoutineSymbolId < 0 then
  begin
    SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
    Exit;
  end;

  if ExpectedKind = skFunction then
  begin
    ChildId := FindDirectTypeNode(C, NodeId);
    if ChildId <> KISTOCHKA_AST_NO_NODE then
      if not SetSymbolTypeFromNode(C, RoutineSymbolId, ChildId, ScopeId) then
        Exit;
  end;

  RoutineScope := C.RoutineScopes[RoutineSymbolId];
  if RoutineScope = KISTOCHKA_NO_SCOPE then
  begin
    RoutineScope := SymbolsCreateScope(C.Table^, ScopeId);
    if RoutineScope = KISTOCHKA_NO_SCOPE then
    begin
      SetFailure(C, semScopeCapacity, NodeId,
        C.Arena^.Nodes[NameId].StartOffset, C.Table^.Error);
      Exit;
    end;
    C.RoutineScopes[RoutineSymbolId] := RoutineScope;
  end;

  { An interface prototype already contributed its parameters. Its matching
    implementation reuses the same routine scope and does not redeclare them. }
  ChildId := C.Arena^.Nodes[NodeId].FirstChild;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and not C.Failed do
  begin
    if not ValidNode(C, ChildId) then
    begin
      SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
      Exit;
    end;
    NewId := C.Arena^.Nodes[ChildId].NextSibling;
    if (ChildId <> NameId) and
       not (WasExisting and
         (C.Arena^.Nodes[ChildId].Kind = akParameter)) then
      AnalyzeNode(C, ChildId, NodeId, RoutineScope, Depth + 1);
    ChildId := NewId;
  end;
end;

procedure AnalyzeNode(var C: TSemanticContext; NodeId,
  ParentId: TAstNodeId; ScopeId: TSymbolScopeId; Depth: LongInt);
var
  ChildScope: TSymbolScopeId;
  ChildId: TAstNodeId;
  Kind: TAstNodeKind;
  SymbolKind: TSymbolKind;
begin
  if C.Failed then
    Exit;
  if Depth > MaxSemanticDepth then
  begin
    SetFailure(C, semNestingTooDeep, NodeId, 0, seCorruptTable);
    Exit;
  end;
  if not ValidNode(C, NodeId) then
  begin
    SetFailure(C, semBadAst, NodeId, 0, seCorruptTable);
    Exit;
  end;

  C.NodeScopes[NodeId] := ScopeId;
  Kind := C.Arena^.Nodes[NodeId].Kind;
  case Kind of
    akConstDeclaration:
      begin
        AnalyzeDeclarationList(C, NodeId, ScopeId, skConstant);
        AnalyzeChildren(C, NodeId, ScopeId, Depth, KISTOCHKA_AST_NO_NODE);
      end;

    akTypeDeclaration:
      begin
        AnalyzeDeclarationList(C, NodeId, ScopeId, skType);
        BindDeclarationType(C, NodeId, ScopeId);
        AnalyzeChildren(C, NodeId, ScopeId, Depth, KISTOCHKA_AST_NO_NODE);
      end;

    akVariableDeclaration:
      begin
        if ValidNode(C, ParentId) and
           (C.Arena^.Nodes[ParentId].Kind = akRecordType) then
          SymbolKind := skField
        else
          SymbolKind := skVariable;
        AnalyzeDeclarationList(C, NodeId, ScopeId, SymbolKind);
        BindDeclarationType(C, NodeId, ScopeId);
        AnalyzeChildren(C, NodeId, ScopeId, Depth, KISTOCHKA_AST_NO_NODE);
      end;

    akParameter:
      begin
        AnalyzeDeclarationList(C, NodeId, ScopeId, skParameter);
        BindDeclarationType(C, NodeId, ScopeId);
        AnalyzeChildren(C, NodeId, ScopeId, Depth, KISTOCHKA_AST_NO_NODE);
      end;

    akRoutineDeclaration:
      AnalyzeRoutine(C, NodeId, ScopeId, Depth);

    akRecordType:
      begin
        ChildScope := SymbolsCreateScope(C.Table^, ScopeId);
        if ChildScope = KISTOCHKA_NO_SCOPE then
        begin
          SetFailure(C, semScopeCapacity, NodeId,
            C.Arena^.Nodes[NodeId].StartOffset, C.Table^.Error);
          Exit;
        end;
        AnalyzeChildren(C, NodeId, ChildScope, Depth,
          KISTOCHKA_AST_NO_NODE);
      end;

    akEnumerationType:
      begin
        AnalyzeDeclarationList(C, NodeId, ScopeId, skEnumerationValue);
        AnalyzeChildren(C, NodeId, ScopeId, Depth,
          KISTOCHKA_AST_NO_NODE);
      end;

  else
    AnalyzeChildren(C, NodeId, ScopeId, Depth,
      KISTOCHKA_AST_NO_NODE);
  end;
end;


function IsNonReferenceIdentifier(const C: TSemanticContext;
  IdentifierId: TAstNodeId): Boolean;
var
  ParentId: TAstNodeId;
  Position: LongInt;
begin
  Result := False;
  if not ValidNode(C, IdentifierId) then
    Exit;
  ParentId := C.Arena^.Nodes[IdentifierId].Parent;
  if not ValidNode(C, ParentId) then
    Exit;

  case C.Arena^.Nodes[ParentId].Kind of
    akProgram, akUnit, akConstDeclaration, akTypeDeclaration,
    akVariableDeclaration, akParameter, akRoutineDeclaration,
    akEnumerationType, akNamedType:
      Result := True;

    akFieldExpression:
      { The first child is the base designator; the second is a field name. }
      Result := C.Arena^.Nodes[ParentId].FirstChild <> IdentifierId;
  end;

  { The statement parser currently stores a designator's base and selectors
    as sibling identifier leaves. Do not resolve a sibling preceded by the
    field-selection dot. Expression ASTs use akFieldExpression above. }
  if not Result and
     (C.Arena^.Nodes[ParentId].Kind in [akAssignment, akCallExpression]) and
     (C.Source <> nil) then
  begin
    Position := C.Arena^.Nodes[IdentifierId].StartOffset - 1;
    while (Position >= 0) and
      (C.Source[Position] in [#9, #10, #13, ' ']) do
      Dec(Position);
    if (Position >= 0) and (C.Source[Position] = '.') then
      Result := True;
  end;
end;

function IsCallTarget(const C: TSemanticContext;
  IdentifierId: TAstNodeId): Boolean;
var
  ParentId: TAstNodeId;
begin
  Result := False;
  if not ValidNode(C, IdentifierId) then
    Exit;
  ParentId := C.Arena^.Nodes[IdentifierId].Parent;
  if not ValidNode(C, ParentId) then
    Exit;
  Result := (C.Arena^.Nodes[ParentId].Kind = akCallExpression) and
    (C.Arena^.Nodes[ParentId].FirstChild = IdentifierId);
end;

function IsPredefinedSystemRoutine(Source: PChar;
  Offset, NameLength: LongInt): Boolean;
begin
  { Minimal System intrinsics needed by the initial executable subset.
    These are marked separately from user symbols, not fabricated declarations. }
  Result :=
    MatchesAsciiName(Source, Offset, NameLength, 'Halt') or
    MatchesAsciiName(Source, Offset, NameLength, 'Inc') or
    MatchesAsciiName(Source, Offset, NameLength, 'Dec') or
    MatchesAsciiName(Source, Offset, NameLength, 'Write') or
    MatchesAsciiName(Source, Offset, NameLength, 'WriteLn') or
    MatchesAsciiName(Source, Offset, NameLength, 'Read') or
    MatchesAsciiName(Source, Offset, NameLength, 'ReadLn') or
    MatchesAsciiName(Source, Offset, NameLength, 'Ord') or
    MatchesAsciiName(Source, Offset, NameLength, 'Chr') or
    MatchesAsciiName(Source, Offset, NameLength, 'Pred') or
    MatchesAsciiName(Source, Offset, NameLength, 'Succ') or
    MatchesAsciiName(Source, Offset, NameLength, 'Low') or
    MatchesAsciiName(Source, Offset, NameLength, 'High') or
    MatchesAsciiName(Source, Offset, NameLength, 'SizeOf') or
    MatchesAsciiName(Source, Offset, NameLength, 'Assigned') or
    MatchesAsciiName(Source, Offset, NameLength, 'New') or
    MatchesAsciiName(Source, Offset, NameLength, 'Dispose') or
    { PByte is the predefined System pointer type and also a cast target. }
    MatchesAsciiName(Source, Offset, NameLength, 'PByte');
end;

procedure ResolveIdentifierReferences(var C: TSemanticContext);
var
  I, StartOffset, NameLength: LongInt;
  ScopeId: TSymbolScopeId;
  SymbolId: TSymbolId;
  Value: TSymbol;
begin
  if C.Failed then
    Exit;

  for I := 0 to C.Arena^.Count - 1 do
  begin
    if C.Arena^.Nodes[I].Kind <> akIdentifier then
      Continue;
    if IsNonReferenceIdentifier(C, I) then
      Continue;

    StartOffset := C.Arena^.Nodes[I].StartOffset;
    NameLength := C.Arena^.Nodes[I].EndOffset - StartOffset;
    ScopeId := C.NodeScopes[I];
    if (NameLength <= 0) or (ScopeId = KISTOCHKA_NO_SCOPE) then
    begin
      SetFailure(C, semBadAst, I, StartOffset, seCorruptTable);
      Exit;
    end;

    SymbolId := SymbolsLookup(C.Table^, ScopeId, StartOffset, NameLength);
    if SymbolId = KISTOCHKA_NO_SYMBOL then
    begin
      if IsCallTarget(C, I) and
         IsPredefinedSystemRoutine(C.Source, StartOffset, NameLength) then
      begin
        C.Arena^.Nodes[I].ResolvedSymbolId :=
          KISTOCHKA_AST_INTRINSIC_SYMBOL;
        Continue;
      end;
      SetFailure(C, semUnknownIdentifier, I, StartOffset, seNone);
      Exit;
    end;

    if IsCallTarget(C, I) then
    begin
      if not SymbolsGet(C.Table^, SymbolId, Value) then
      begin
        SetFailure(C, semBadAst, I, StartOffset, seCorruptTable);
        Exit;
      end;
      { A named type in call position is a type conversion. }
      if not (Value.Kind in [skProcedure, skFunction, skType]) then
      begin
        SetFailure(C, semNotCallable, I, StartOffset, seNone);
        Exit;
      end;
    end;

    C.Arena^.Nodes[I].ResolvedSymbolId := SymbolId;
  end;
end;

procedure RequireRoutineImplementations(var C: TSemanticContext;
  RootId: TAstNodeId);
var
  I: LongInt;
  Symbol: TSymbol;
begin
  if C.Failed then
    Exit;
  for I := 0 to C.Table^.SymbolCount - 1 do
  begin
    if not SymbolsGet(C.Table^, I, Symbol) then
    begin
      SetFailure(C, semSymbolTable, RootId, 0, C.Table^.Error);
      Exit;
    end;
    if (Symbol.Kind in [skProcedure, skFunction]) and
       not Symbol.HasDefinition then
    begin
      SetFailure(C, semRoutineMissingImplementation, RootId,
        Symbol.DeclarationOffset, seNone);
      Exit;
    end;
  end;
end;


function IsIntegerType(Kind: TSymbolTypeKind): Boolean;
begin
  Result := Kind in [stByte, stWord, stLongWord, stQWord,
    stLongInt, stInt64, stPtrUInt];
end;

function IntegerResultType(A, B: TSymbolTypeKind): TSymbolTypeKind;
begin
  if (A = stQWord) or (B = stQWord) then
    Result := stQWord
  else if (A = stInt64) or (B = stInt64) then
    Result := stInt64
  else if (A = stPtrUInt) or (B = stPtrUInt) then
    Result := stPtrUInt
  else if (A = stLongWord) or (B = stLongWord) then
    Result := stLongWord
  else
    Result := stLongInt;
end;

function ResolveEffectiveSymbolType(const C: TSemanticContext;
  SymbolId: TSymbolId; out Kind: TSymbolTypeKind): Boolean;
var
  Value: TSymbol;
  Steps: LongInt;
begin
  Result := False;
  Kind := stUnknown;
  for Steps := 0 to C.Table^.SymbolCount do
  begin
    if not SymbolsGet(C.Table^, SymbolId, Value) then
      Exit;
    Kind := Value.TypeKind;
    if Kind <> stNamed then
    begin
      Result := Kind <> stUnknown;
      Exit;
    end;
    SymbolId := Value.TypeSymbolId;
    if SymbolId = KISTOCHKA_NO_SYMBOL then
      Exit;
  end;
end;

function BuiltinTypeFromToken(TokenCode: LongInt;
  out Kind: TSymbolTypeKind): Boolean;
begin
  Result := True;
  case TTokenKind(TokenCode) of
    tkByte: Kind := stByte;
    tkWord: Kind := stWord;
    tkLongWord: Kind := stLongWord;
    tkQWord: Kind := stQWord;
    tkLongInt: Kind := stLongInt;
    tkInt64: Kind := stInt64;
    tkBoolean: Kind := stBoolean;
    tkChar: Kind := stChar;
    tkPointer: Kind := stPointer;
    tkPtrUInt: Kind := stPtrUInt;
  else
    Kind := stUnknown;
    Result := False;
  end;
end;

function IsVoidSystemRoutine(Source: PChar;
  Offset, NameLength: LongInt): Boolean;
begin
  Result :=
    MatchesAsciiName(Source, Offset, NameLength, 'Halt') or
    MatchesAsciiName(Source, Offset, NameLength, 'Inc') or
    MatchesAsciiName(Source, Offset, NameLength, 'Dec') or
    MatchesAsciiName(Source, Offset, NameLength, 'Write') or
    MatchesAsciiName(Source, Offset, NameLength, 'WriteLn') or
    MatchesAsciiName(Source, Offset, NameLength, 'Read') or
    MatchesAsciiName(Source, Offset, NameLength, 'ReadLn') or
    MatchesAsciiName(Source, Offset, NameLength, 'New') or
    MatchesAsciiName(Source, Offset, NameLength, 'Dispose');
end;

function InferExpressionType(var C: TSemanticContext;
  NodeId: TAstNodeId; out Kind: TSymbolTypeKind): Boolean; forward;

function InferExpressionType(var C: TSemanticContext;
  NodeId: TAstNodeId; out Kind: TSymbolTypeKind): Boolean;
var
  ChildId, RightId, CalleeId, ArgumentId, ParentId: TAstNodeId;
  LeftKind, RightKind: TSymbolTypeKind;
  SymbolId: TSymbolId;
  Symbol: TSymbol;
  OperatorKind: TTokenKind;
begin
  Result := False;
  Kind := stUnknown;
  if C.Failed or not ValidNode(C, NodeId) then
    Exit;

  case C.Arena^.Nodes[NodeId].Kind of
    akExpression:
      begin
        ChildId := C.Arena^.Nodes[NodeId].FirstChild;
        if ChildId <> KISTOCHKA_AST_NO_NODE then
          Result := InferExpressionType(C, ChildId, Kind);
      end;

    akIntegerLiteral:
      begin
        if C.Arena^.Nodes[NodeId].Value <= QWord(High(LongInt)) then
          Kind := stLongInt
        else
          Kind := stQWord;
        Result := True;
      end;

    akCharacterLiteral:
      begin
        Kind := stChar;
        Result := True;
      end;

    akBooleanLiteral:
      begin
        Kind := stBoolean;
        Result := True;
      end;

    akNilLiteral:
      begin
        Kind := stPointer;
        Result := True;
      end;

    akIdentifier:
      begin
        SymbolId := C.Arena^.Nodes[NodeId].ResolvedSymbolId;
        if SymbolId < 0 then
          Exit;
        Result := ResolveEffectiveSymbolType(C, SymbolId, Kind);
      end;

    akUnaryExpression:
      begin
        ChildId := C.Arena^.Nodes[NodeId].FirstChild;
        if ChildId = KISTOCHKA_AST_NO_NODE then
          Exit;
        if not InferExpressionType(C, ChildId, LeftKind) then
          Exit;
        OperatorKind := TTokenKind(C.Arena^.Nodes[NodeId].OperatorCode);
        case OperatorKind of
          tkPlus, tkMinus:
            begin
              if not IsIntegerType(LeftKind) then
              begin
                SetFailure(C, semOperatorTypeMismatch, NodeId,
                  C.Arena^.Nodes[NodeId].StartOffset, seBadType);
                Exit;
              end;
              Kind := LeftKind;
              Result := True;
            end;
          tkNot:
            begin
              if not (IsIntegerType(LeftKind) or (LeftKind = stBoolean)) then
              begin
                SetFailure(C, semOperatorTypeMismatch, NodeId,
                  C.Arena^.Nodes[NodeId].StartOffset, seBadType);
                Exit;
              end;
              Kind := LeftKind;
              Result := True;
            end;
          tkAt:
            begin
              Kind := stPointer;
              Result := True;
            end;
        end;
      end;

    akBinaryExpression:
      begin
        ChildId := C.Arena^.Nodes[NodeId].FirstChild;
        if ChildId = KISTOCHKA_AST_NO_NODE then
          Exit;
        RightId := C.Arena^.Nodes[ChildId].NextSibling;
        if RightId = KISTOCHKA_AST_NO_NODE then
          Exit;
        if not InferExpressionType(C, ChildId, LeftKind) then
          Exit;
        if not InferExpressionType(C, RightId, RightKind) then
          Exit;
        OperatorKind := TTokenKind(C.Arena^.Nodes[NodeId].OperatorCode);

        case OperatorKind of
          tkEqual, tkNotEqual, tkLess, tkLessEqual,
          tkGreater, tkGreaterEqual:
            begin
              if (IsIntegerType(LeftKind) and IsIntegerType(RightKind)) or
                 ((LeftKind = RightKind) and
                   (LeftKind in [stBoolean, stChar, stPointer])) then
              begin
                Kind := stBoolean;
                Result := True;
              end
              else
                SetFailure(C, semOperatorTypeMismatch, NodeId,
                  C.Arena^.Nodes[NodeId].StartOffset, seBadType);
            end;

          tkAnd, tkOr, tkXor:
            begin
              if (LeftKind = stBoolean) and (RightKind = stBoolean) then
              begin
                Kind := stBoolean;
                Result := True;
              end
              else if IsIntegerType(LeftKind) and IsIntegerType(RightKind) then
              begin
                Kind := IntegerResultType(LeftKind, RightKind);
                Result := True;
              end
              else
                SetFailure(C, semOperatorTypeMismatch, NodeId,
                  C.Arena^.Nodes[NodeId].StartOffset, seBadType);
            end;

          tkPlus, tkMinus, tkStar, tkDiv, tkMod, tkShl, tkShr:
            begin
              if IsIntegerType(LeftKind) and IsIntegerType(RightKind) then
              begin
                Kind := IntegerResultType(LeftKind, RightKind);
                Result := True;
              end
              else
                SetFailure(C, semOperatorTypeMismatch, NodeId,
                  C.Arena^.Nodes[NodeId].StartOffset, seBadType);
            end;
        end;
      end;

    akNamedType:
      begin
        ParentId := C.Arena^.Nodes[NodeId].Parent;
        if not ValidNode(C, ParentId) or
           (C.Arena^.Nodes[ParentId].Kind <> akCallExpression) or
           (C.Arena^.Nodes[ParentId].FirstChild = NodeId) then
          Exit;
        CalleeId := C.Arena^.Nodes[ParentId].FirstChild;
        if not ValidNode(C, CalleeId) or
           (C.Arena^.Nodes[CalleeId].Kind <> akIdentifier) then
          Exit;
        if not (MatchesAsciiName(C.Source,
          C.Arena^.Nodes[CalleeId].StartOffset,
          C.Arena^.Nodes[CalleeId].EndOffset -
            C.Arena^.Nodes[CalleeId].StartOffset, 'High') or
          MatchesAsciiName(C.Source,
          C.Arena^.Nodes[CalleeId].StartOffset,
          C.Arena^.Nodes[CalleeId].EndOffset -
            C.Arena^.Nodes[CalleeId].StartOffset, 'Low') or
          MatchesAsciiName(C.Source,
          C.Arena^.Nodes[CalleeId].StartOffset,
          C.Arena^.Nodes[CalleeId].EndOffset -
            C.Arena^.Nodes[CalleeId].StartOffset, 'SizeOf')) then
          Exit;
        Result := BuiltinTypeFromToken(
          C.Arena^.Nodes[NodeId].OperatorCode, Kind);
      end;

    akCallExpression:
      begin
        CalleeId := C.Arena^.Nodes[NodeId].FirstChild;
        if CalleeId = KISTOCHKA_AST_NO_NODE then
          Exit;
        if C.Arena^.Nodes[CalleeId].Kind = akNamedType then
        begin
          Result := BuiltinTypeFromToken(
            C.Arena^.Nodes[CalleeId].OperatorCode, Kind);
          Exit;
        end;
        if C.Arena^.Nodes[CalleeId].Kind <> akIdentifier then
          Exit;

        SymbolId := C.Arena^.Nodes[CalleeId].ResolvedSymbolId;
        if SymbolId = KISTOCHKA_AST_INTRINSIC_SYMBOL then
        begin
          if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'PByte') then
          begin
            Kind := stPointer;
            Result := True;
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Ord') then
          begin
            Kind := stLongInt;
            Result := True;
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Chr') then
          begin
            Kind := stChar;
            Result := True;
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Assigned') then
          begin
            Kind := stBoolean;
            Result := True;
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'SizeOf') then
          begin
            Kind := stPtrUInt;
            Result := True;
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Pred') or
             MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Succ') then
          begin
            ArgumentId := C.Arena^.Nodes[CalleeId].NextSibling;
            if ArgumentId <> KISTOCHKA_AST_NO_NODE then
              Result := InferExpressionType(C, ArgumentId, Kind);
          end
          else if MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Low') or
             MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'High') then
          begin
            ArgumentId := C.Arena^.Nodes[CalleeId].NextSibling;
            if (ArgumentId <> KISTOCHKA_AST_NO_NODE) and
               InferExpressionType(C, ArgumentId, LeftKind) then
            begin
              if IsIntegerType(LeftKind) or
                 (LeftKind in [stBoolean, stChar, stEnumeration]) then
              begin
                Kind := LeftKind;
                Result := True;
              end
              else if LeftKind = stArray then
              begin
                Kind := stLongInt;
                Result := True;
              end;
            end;
          end
          else if IsVoidSystemRoutine(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset) then
            SetFailure(C, semNotCallable, CalleeId,
              C.Arena^.Nodes[CalleeId].StartOffset, seNone);
          Exit;
        end;
        if SymbolId < 0 then
          Exit;
        if not SymbolsGet(C.Table^, SymbolId, Symbol) then
        begin
          SetFailure(C, semBadAst, CalleeId,
            C.Arena^.Nodes[CalleeId].StartOffset, seCorruptTable);
          Exit;
        end;
        if Symbol.Kind = skProcedure then
        begin
          SetFailure(C, semNotCallable, CalleeId,
            C.Arena^.Nodes[CalleeId].StartOffset, seNone);
          Exit;
        end;
        if Symbol.Kind in [skFunction, skType] then
          Result := ResolveEffectiveSymbolType(C, SymbolId, Kind);
      end;

  else
    { Fields, array elements and pointer dereferences need member/pointee
      metadata that the initial symbol table does not yet retain. }
    Result := False;
  end;
end;



procedure ValidateTypeDescriptorNodes(var C: TSemanticContext);
var
  I, ParentId, CalleeId: TAstNodeId;
  Allowed: Boolean;
begin
  if C.Failed then
    Exit;
  for I := 0 to C.Arena^.Count - 1 do
  begin
    if C.Arena^.Nodes[I].Kind <> akNamedType then
      Continue;
    ParentId := C.Arena^.Nodes[I].Parent;
    if not ValidNode(C, ParentId) then
    begin
      SetFailure(C, semBadAst, I,
        C.Arena^.Nodes[I].StartOffset, seCorruptTable);
      Exit;
    end;

    Allowed := C.Arena^.Nodes[ParentId].Kind in
      [akTypeDeclaration, akVariableDeclaration, akParameter,
       akRoutineDeclaration, akPointerType, akArrayType];
    if C.Arena^.Nodes[ParentId].Kind = akCallExpression then
    begin
      Allowed := C.Arena^.Nodes[ParentId].FirstChild = I;
      if not Allowed then
      begin
        CalleeId := C.Arena^.Nodes[ParentId].FirstChild;
        if ValidNode(C, CalleeId) and
           (C.Arena^.Nodes[CalleeId].Kind = akIdentifier) then
          Allowed :=
            MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'High') or
            MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'Low') or
            MatchesAsciiName(C.Source,
              C.Arena^.Nodes[CalleeId].StartOffset,
              C.Arena^.Nodes[CalleeId].EndOffset -
                C.Arena^.Nodes[CalleeId].StartOffset, 'SizeOf');
      end;
    end;
    if not Allowed then
    begin
      SetFailure(C, semUnknownType, I,
        C.Arena^.Nodes[I].StartOffset, seBadType);
      Exit;
    end;
  end;
end;

procedure BindConstantTypes(var C: TSemanticContext);
var
  I, Pass, NameId, ExpressionId: TAstNodeId;
  ScopeId: TSymbolScopeId;
  NameOffset, NameLength: LongInt;
  SymbolId: TSymbolId;
  Value: TSymbol;
  Kind: TSymbolTypeKind;
  Changed: Boolean;
begin
  if C.Failed then
    Exit;

  { Constants may refer to earlier constants. Revisit unresolved declarations
    until no more types can be inferred, bounded by the symbol count. }
  for Pass := 0 to C.Table^.SymbolCount do
  begin
    Changed := False;
    for I := 0 to C.Arena^.Count - 1 do
    begin
      if C.Arena^.Nodes[I].Kind <> akConstDeclaration then
        Continue;
      NameId := C.Arena^.Nodes[I].FirstChild;
      if not ValidNode(C, NameId) or
         (C.Arena^.Nodes[NameId].Kind <> akIdentifier) then
      begin
        SetFailure(C, semBadAst, I,
          C.Arena^.Nodes[I].StartOffset, seCorruptTable);
        Exit;
      end;
      ExpressionId := C.Arena^.Nodes[NameId].NextSibling;
      if not ValidNode(C, ExpressionId) or
         (C.Arena^.Nodes[ExpressionId].Kind <> akExpression) then
      begin
        SetFailure(C, semBadAst, I,
          C.Arena^.Nodes[I].StartOffset, seCorruptTable);
        Exit;
      end;

      ScopeId := C.NodeScopes[I];
      NameOffset := C.Arena^.Nodes[NameId].StartOffset;
      NameLength := C.Arena^.Nodes[NameId].EndOffset - NameOffset;
      SymbolId := SymbolsLookupLocal(C.Table^, ScopeId,
        NameOffset, NameLength);
      if SymbolId = KISTOCHKA_NO_SYMBOL then
      begin
        SetFailure(C, semBadAst, NameId, NameOffset, seCorruptTable);
        Exit;
      end;
      if not SymbolsGet(C.Table^, SymbolId, Value) then
      begin
        SetFailure(C, semBadAst, NameId, NameOffset, seCorruptTable);
        Exit;
      end;
      if Value.TypeKind <> stUnknown then
        Continue;

      if not InferExpressionType(C, ExpressionId, Kind) then
      begin
        if C.Failed then
          Exit;
        Continue;
      end;
      if not SymbolsSetType(C.Table^, SymbolId, Kind,
        KISTOCHKA_NO_SYMBOL) then
      begin
        SetFailure(C, semSymbolTable, NameId, NameOffset, C.Table^.Error);
        Exit;
      end;
      Changed := True;
    end;
    if C.Failed or not Changed then
      Break;
  end;

  if C.Failed then
    Exit;
  for I := 0 to C.Table^.SymbolCount - 1 do
  begin
    if not SymbolsGet(C.Table^, I, Value) then
    begin
      SetFailure(C, semSymbolTable, KISTOCHKA_AST_NO_NODE, 0,
        C.Table^.Error);
      Exit;
    end;
    if (Value.Kind = skConstant) and (Value.TypeKind = stUnknown) then
    begin
      SetFailure(C, semUnknownType, KISTOCHKA_AST_NO_NODE,
        Value.DeclarationOffset, seBadType);
      Exit;
    end;
  end;
end;

function IsAssignmentCompatible(Target, Source: TSymbol;
  TargetKind, SourceKind: TSymbolTypeKind): Boolean;
begin
  Result := False;
  if IsIntegerType(TargetKind) and IsIntegerType(SourceKind) then
    Result := True
  else if (TargetKind = stBoolean) and (SourceKind = stBoolean) then
    Result := True
  else if (TargetKind = stChar) and (SourceKind = stChar) then
    Result := True
  else if (TargetKind = stPointer) and (SourceKind = stPointer) then
    Result := True
  else if (Target.TypeKind = stNamed) and (Source.TypeKind = stNamed) and
          (Target.TypeSymbolId = Source.TypeSymbolId) then
    Result := True
  else if (TargetKind = SourceKind) and
          (TargetKind in [stRecord, stArray, stEnumeration]) and
          (Target.TypeKind <> stNamed) and (Source.TypeKind <> stNamed) then
    Result := True;
end;

procedure CheckStatementTypes(var C: TSemanticContext);
var
  I, LeftId, RightId, ChildId: TAstNodeId;
  SymbolId: TSymbolId;
  Target, Source: TSymbol;
  TargetKind, SourceKind: TSymbolTypeKind;
  ParentId: TAstNodeId;
begin
  if C.Failed then
    Exit;

  for I := 0 to C.Arena^.Count - 1 do
  begin
    if C.Arena^.Nodes[I].Kind = akAssignment then
    begin
      LeftId := C.Arena^.Nodes[I].FirstChild;
      if not ValidNode(C, LeftId) then
        Continue;
      RightId := C.Arena^.Nodes[LeftId].NextSibling;
      if not ValidNode(C, RightId) or
         (C.Arena^.Nodes[RightId].Kind <> akExpression) or
         (C.Arena^.Nodes[LeftId].Kind <> akIdentifier) then
        Continue;
      SymbolId := C.Arena^.Nodes[LeftId].ResolvedSymbolId;
      if SymbolId < 0 then
        Continue;
      if not SymbolsGet(C.Table^, SymbolId, Target) then
      begin
        SetFailure(C, semBadAst, LeftId,
          C.Arena^.Nodes[LeftId].StartOffset, seCorruptTable);
        Exit;
      end;
      if not (Target.Kind in [skVariable, skParameter, skField, skFunction]) then
      begin
        SetFailure(C, semNotAssignable, LeftId,
          C.Arena^.Nodes[LeftId].StartOffset, seNone);
        Exit;
      end;
      if not ResolveEffectiveSymbolType(C, SymbolId, TargetKind) then
        Continue;
      if not InferExpressionType(C, RightId, SourceKind) then
      begin
        if C.Failed then
          Exit;
        Continue;
      end;
      { A direct identifier or function/type call preserves its declared
        alias identity. Computed expressions retain only their inferred kind. }
      Source.Kind := skConstant;
      Source.TypeKind := SourceKind;
      Source.TypeSymbolId := KISTOCHKA_NO_SYMBOL;
      ChildId := C.Arena^.Nodes[RightId].FirstChild;
      if ValidNode(C, ChildId) then
      begin
        if C.Arena^.Nodes[ChildId].Kind = akIdentifier then
          SymbolId := C.Arena^.Nodes[ChildId].ResolvedSymbolId
        else if C.Arena^.Nodes[ChildId].Kind = akCallExpression then
        begin
          ParentId := C.Arena^.Nodes[ChildId].FirstChild;
          if ValidNode(C, ParentId) and
             (C.Arena^.Nodes[ParentId].Kind = akIdentifier) then
            SymbolId := C.Arena^.Nodes[ParentId].ResolvedSymbolId
          else
            SymbolId := KISTOCHKA_NO_SYMBOL;
        end
        else
          SymbolId := KISTOCHKA_NO_SYMBOL;
        if SymbolId >= 0 then
          if not SymbolsGet(C.Table^, SymbolId, Source) then
          begin
            SetFailure(C, semBadAst, RightId,
              C.Arena^.Nodes[RightId].StartOffset, seCorruptTable);
            Exit;
          end;
      end;
      if not IsAssignmentCompatible(Target, Source,
        TargetKind, SourceKind) then
      begin
        SetFailure(C, semAssignmentTypeMismatch, I,
          C.Arena^.Nodes[I].StartOffset, seBadType);
        Exit;
      end;
    end;

    if C.Arena^.Nodes[I].Kind = akExpression then
    begin
      ParentId := C.Arena^.Nodes[I].Parent;
      if not ValidNode(C, ParentId) then
        Continue;
      if C.Arena^.Nodes[ParentId].Kind in
        [akIfStatement, akWhileStatement, akRepeatStatement] then
      begin
        ChildId := KISTOCHKA_AST_NO_NODE;
        if InferExpressionType(C, I, SourceKind) then
        begin
          if SourceKind <> stBoolean then
          begin
            SetFailure(C, semConditionTypeMismatch, I,
              C.Arena^.Nodes[I].StartOffset, seBadType);
            Exit;
          end;
        end
        else if C.Failed then
          Exit;
      end;
    end;
  end;
end;

function AnalyzeDeclarations(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; RootId: TAstNodeId;
  var Table: TSymbolTable; out Error: TSemanticError): Boolean;
var
  C: TSemanticContext;
  RootScope: TSymbolScopeId;
  I: LongInt;
begin
  Error.Code := semNone;
  Error.SymbolError := seNone;
  Error.SymbolId := KISTOCHKA_NO_SYMBOL;
  Error.NodeId := KISTOCHKA_AST_NO_NODE;
  Error.Offset := 0;

  SymbolsInit(Table, Source, SourceLength);
  if (SourceLength < 0) or
     ((SourceLength > 0) and (Source = nil)) or
     (Arena.SourceLength <> SourceLength) or
     not AstValidate(Arena) or
     (RootId < 0) or (RootId >= Arena.Count) or
     not (Arena.Nodes[RootId].Kind in [akProgram, akUnit]) then
  begin
    Error.Code := semBadAst;
    Error.SymbolError := seCorruptTable;
    Result := False;
    Exit;
  end;

  C.Source := Source;
  C.SourceLength := SourceLength;
  C.Arena := @Arena;
  C.Table := @Table;
  C.Failed := False;
  C.Error := Error;
  for I := 0 to KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1 do
    C.RoutineScopes[I] := KISTOCHKA_NO_SCOPE;
  for I := 0 to KISTOCHKA_AST_MAX_NODES - 1 do
    C.NodeScopes[I] := KISTOCHKA_NO_SCOPE;

  RootScope := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  if RootScope = KISTOCHKA_NO_SCOPE then
  begin
    Error.Code := semScopeCapacity;
    Error.SymbolError := Table.Error;
    Result := False;
    Exit;
  end;

  AnalyzeNode(C, RootId, KISTOCHKA_AST_NO_NODE, RootScope, 0);
  if not C.Failed then
    ResolveIdentifierReferences(C);
  if not C.Failed then
    ValidateTypeDescriptorNodes(C);
  if not C.Failed then
    BindConstantTypes(C);
  if not C.Failed then
    RequireRoutineImplementations(C, RootId);
  if not C.Failed then
    CheckStatementTypes(C);
  if not C.Failed and not SymbolsValidate(Table) then
    SetFailure(C, semSymbolTable, RootId, 0, Table.Error);

  Error := C.Error;
  Result := not C.Failed;
end;

end.
