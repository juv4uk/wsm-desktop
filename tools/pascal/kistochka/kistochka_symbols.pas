{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  К╕сточка: ф╕ксована таблиця символ╕в для Pascal-п╕дмножини.

  ╤м'я не коп╕ю╓ться: символ збер╕га╓ byte-span у незм╕нному source buffer.
  Це прибира╓ штучний л╕м╕т довжини ╕ не створю╓ динам╕чних рядк╕в.
  Pascal-╕дентиф╕катори пор╕внюються без урахування ASCII-рег╕стру.
}
unit kistochka_symbols;

{$mode fpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}

interface

const
  KISTOCHKA_SYMBOL_MAX_SCOPES = 128;
  KISTOCHKA_SYMBOL_MAX_SYMBOLS = 2048;
  KISTOCHKA_NO_SCOPE = -1;
  KISTOCHKA_NO_SYMBOL = -1;

type
  TSymbolScopeId = LongInt;
  TSymbolId = LongInt;

  TSymbolKind = (
    skConstant,
    skType,
    skVariable,
    skProcedure,
    skFunction,
    skParameter,
    skField,
    skEnumerationValue
  );

  TSymbolTypeKind = (
    stUnknown,
    stByte,
    stWord,
    stLongWord,
    stQWord,
    stLongInt,
    stInt64,
    stBoolean,
    stChar,
    stPtrUInt,
    stPointer,
    stArray,
    stRecord,
    stEnumeration,
    stNamed
  );

  TSymbolError = (
    seNone,
    seBadSource,
    seBadNameSpan,
    seBadScope,
    seScopeCapacity,
    seSymbolCapacity,
    seDuplicateName,
    seBadDeclarationOffset,
    seNotRoutine,
    seNotConstant,
    seBadType,
    seTypeAlreadySet,
    seTypeCycle,
    seCorruptTable
  );

  TSymbol = record
    NameOffset: LongInt;
    NameLength: LongInt;
    Kind: TSymbolKind;
    TypeKind: TSymbolTypeKind;
    TypeSymbolId: TSymbolId;
    ScopeId: TSymbolScopeId;
    DeclarationOffset: LongInt;
    ConstantValue: QWord;
    HasConstantValue: Boolean;
    HasDefinition: Boolean;
    NextInScope: TSymbolId;
  end;

  TSymbolScope = record
    Parent: TSymbolScopeId;
    Depth: LongInt;
    FirstSymbol: TSymbolId;
    LastSymbol: TSymbolId;
  end;

  TSymbolTable = record
    Source: PChar;
    SourceLength: LongInt;
    Scopes: array[0..KISTOCHKA_SYMBOL_MAX_SCOPES - 1] of TSymbolScope;
    Symbols: array[0..KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1] of TSymbol;
    ScopeCount: LongInt;
    SymbolCount: LongInt;
    Error: TSymbolError;
  end;

procedure SymbolsInit(var Table: TSymbolTable; Source: PChar;
  SourceLength: LongInt);

function SymbolsCreateScope(var Table: TSymbolTable;
  ParentScope: TSymbolScopeId): TSymbolScopeId;

function SymbolsDeclare(var Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt;
  Kind: TSymbolKind; DeclarationOffset: LongInt;
  var SymbolId: TSymbolId): Boolean;

function SymbolsLookupLocal(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt): TSymbolId;

function SymbolsLookup(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt): TSymbolId;

function SymbolsGet(const Table: TSymbolTable; SymbolId: TSymbolId;
  var Value: TSymbol): Boolean;

function SymbolsSetType(var Table: TSymbolTable; SymbolId: TSymbolId;
  TypeKind: TSymbolTypeKind; TypeSymbolId: TSymbolId): Boolean;

function SymbolsSetConstantValue(var Table: TSymbolTable;
  SymbolId: TSymbolId; Value: QWord): Boolean;

function SymbolsMarkDefined(var Table: TSymbolTable;
  SymbolId: TSymbolId): Boolean;

function SymbolsValidate(const Table: TSymbolTable): Boolean;

implementation

procedure SetError(var Table: TSymbolTable; Error: TSymbolError);
begin
  if Table.Error = seNone then
    Table.Error := Error;
end;

function IsValidScope(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId): Boolean;
begin
  IsValidScope := (ScopeId >= 0) and (ScopeId < Table.ScopeCount);
end;

function IsValidSymbol(const Table: TSymbolTable;
  SymbolId: TSymbolId): Boolean;
begin
  IsValidSymbol := (SymbolId >= 0) and (SymbolId < Table.SymbolCount);
end;

function TypeReferenceWouldCycle(const Table: TSymbolTable;
  SymbolId, TypeSymbolId: TSymbolId): Boolean;
var
  Current: TSymbolId;
  Steps: LongInt;
begin
  TypeReferenceWouldCycle := False;
  Current := TypeSymbolId;
  Steps := 0;
  while Current <> KISTOCHKA_NO_SYMBOL do
  begin
    if not IsValidSymbol(Table, Current) or
       (Steps >= Table.SymbolCount) then
    begin
      TypeReferenceWouldCycle := True;
      Exit;
    end;
    if Current = SymbolId then
    begin
      TypeReferenceWouldCycle := True;
      Exit;
    end;
    if Table.Symbols[Current].TypeKind <> stNamed then
      Exit;
    Current := Table.Symbols[Current].TypeSymbolId;
    Steps := Steps + 1;
  end;
end;

function FoldAscii(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    FoldAscii := Chr(Ord(C) - Ord('A') + Ord('a'))
  else
    FoldAscii := C;
end;

function IsNameStart(C: Char): Boolean;
begin
  IsNameStart := ((C >= 'a') and (C <= 'z')) or
    ((C >= 'A') and (C <= 'Z')) or (C = '_');
end;

function IsNamePart(C: Char): Boolean;
begin
  IsNamePart := IsNameStart(C) or ((C >= '0') and (C <= '9'));
end;

function IsValidNameSpan(const Table: TSymbolTable;
  NameOffset, NameLength: LongInt): Boolean;
var
  I: LongInt;
begin
  IsValidNameSpan := False;
  if (Table.Source = nil) or (NameOffset < 0) or
     (NameLength <= 0) or (NameOffset > Table.SourceLength) or
     (NameLength > Table.SourceLength - NameOffset) then
    Exit;
  if not IsNameStart(Table.Source[NameOffset]) then
    Exit;
  for I := 1 to NameLength - 1 do
    if not IsNamePart(Table.Source[NameOffset + I]) then
      Exit;
  IsValidNameSpan := True;
end;

function NameEquals(const Table: TSymbolTable; const Stored: TSymbol;
  NameOffset, NameLength: LongInt): Boolean;
var
  I: LongInt;
  StoredChar, GivenChar: Char;
begin
  NameEquals := False;
  { Один прох╕д зам╕сть трьох: перев╕рка обох span-╕в ╕ пор╕вняння йдуть
    разом, тож кожен байт ╕мен╕ чита╓ться один раз, а не трич╕. }
  if (Stored.NameLength <> NameLength) or (Table.Source = nil) or
     (NameLength <= 0) or
     (Stored.NameOffset < 0) or (NameOffset < 0) or
     (Stored.NameOffset > Table.SourceLength) or
     (NameOffset > Table.SourceLength) or
     (NameLength > Table.SourceLength - Stored.NameOffset) or
     (NameLength > Table.SourceLength - NameOffset) then
    Exit;

  StoredChar := Table.Source[Stored.NameOffset];
  GivenChar := Table.Source[NameOffset];
  if not IsNameStart(StoredChar) or not IsNameStart(GivenChar) then
    Exit;
  if FoldAscii(StoredChar) <> FoldAscii(GivenChar) then
    Exit;

  for I := 1 to NameLength - 1 do
  begin
    StoredChar := Table.Source[Stored.NameOffset + I];
    GivenChar := Table.Source[NameOffset + I];
    if not IsNamePart(StoredChar) or not IsNamePart(GivenChar) then
      Exit;
    if FoldAscii(StoredChar) <> FoldAscii(GivenChar) then
      Exit;
  end;

  NameEquals := True;
end;

procedure SymbolsInit(var Table: TSymbolTable; Source: PChar;
  SourceLength: LongInt);
var
  I: LongInt;
begin
  Table.Source := Source;
  Table.SourceLength := SourceLength;
  Table.ScopeCount := 0;
  Table.SymbolCount := 0;
  Table.Error := seNone;

  if (SourceLength < 0) or
     ((SourceLength > 0) and (Source = nil)) then
    SetError(Table, seBadSource);

  for I := 0 to KISTOCHKA_SYMBOL_MAX_SCOPES - 1 do
  begin
    Table.Scopes[I].Parent := KISTOCHKA_NO_SCOPE;
    Table.Scopes[I].Depth := 0;
    Table.Scopes[I].FirstSymbol := KISTOCHKA_NO_SYMBOL;
    Table.Scopes[I].LastSymbol := KISTOCHKA_NO_SYMBOL;
  end;

  for I := 0 to KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1 do
  begin
    Table.Symbols[I].NameOffset := 0;
    Table.Symbols[I].NameLength := 0;
    Table.Symbols[I].TypeKind := stUnknown;
    Table.Symbols[I].TypeSymbolId := KISTOCHKA_NO_SYMBOL;
    Table.Symbols[I].ScopeId := KISTOCHKA_NO_SCOPE;
    Table.Symbols[I].DeclarationOffset := 0;
    Table.Symbols[I].ConstantValue := 0;
    Table.Symbols[I].HasConstantValue := False;
    Table.Symbols[I].HasDefinition := False;
    Table.Symbols[I].NextInScope := KISTOCHKA_NO_SYMBOL;
  end;
end;

function SymbolsCreateScope(var Table: TSymbolTable;
  ParentScope: TSymbolScopeId): TSymbolScopeId;
var
  ScopeId: TSymbolScopeId;
begin
  SymbolsCreateScope := KISTOCHKA_NO_SCOPE;
  if Table.Error <> seNone then
    Exit;

  if (ParentScope <> KISTOCHKA_NO_SCOPE) and
     not IsValidScope(Table, ParentScope) then
  begin
    SetError(Table, seBadScope);
    Exit;
  end;

  if Table.ScopeCount >= KISTOCHKA_SYMBOL_MAX_SCOPES then
  begin
    SetError(Table, seScopeCapacity);
    Exit;
  end;

  ScopeId := Table.ScopeCount;
  Table.Scopes[ScopeId].Parent := ParentScope;
  if ParentScope = KISTOCHKA_NO_SCOPE then
    Table.Scopes[ScopeId].Depth := 0
  else
    Table.Scopes[ScopeId].Depth := Table.Scopes[ParentScope].Depth + 1;
  Table.Scopes[ScopeId].FirstSymbol := KISTOCHKA_NO_SYMBOL;
  Table.Scopes[ScopeId].LastSymbol := KISTOCHKA_NO_SYMBOL;

  Table.ScopeCount := Table.ScopeCount + 1;
  SymbolsCreateScope := ScopeId;
end;

function SymbolsLookupLocal(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt): TSymbolId;
var
  Current: TSymbolId;
  Steps: LongInt;
begin
  SymbolsLookupLocal := KISTOCHKA_NO_SYMBOL;
  if not IsValidScope(Table, ScopeId) or
     not IsValidNameSpan(Table, NameOffset, NameLength) then
    Exit;

  Current := Table.Scopes[ScopeId].FirstSymbol;
  Steps := 0;
  while Current <> KISTOCHKA_NO_SYMBOL do
  begin
    if not IsValidSymbol(Table, Current) or
       (Steps >= Table.SymbolCount) then
      Exit;
    if NameEquals(Table, Table.Symbols[Current], NameOffset, NameLength) then
    begin
      SymbolsLookupLocal := Current;
      Exit;
    end;
    Current := Table.Symbols[Current].NextInScope;
    Steps := Steps + 1;
  end;
end;

function SymbolsLookup(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt): TSymbolId;
var
  CurrentScope: TSymbolScopeId;
  Steps: LongInt;
begin
  SymbolsLookup := KISTOCHKA_NO_SYMBOL;
  if not IsValidScope(Table, ScopeId) or
     not IsValidNameSpan(Table, NameOffset, NameLength) then
    Exit;

  CurrentScope := ScopeId;
  Steps := 0;
  while CurrentScope <> KISTOCHKA_NO_SCOPE do
  begin
    if not IsValidScope(Table, CurrentScope) or
       (Steps >= Table.ScopeCount) then
      Exit;
    SymbolsLookup := SymbolsLookupLocal(Table, CurrentScope, NameOffset, NameLength);
    if SymbolsLookup <> KISTOCHKA_NO_SYMBOL then
      Exit;
    CurrentScope := Table.Scopes[CurrentScope].Parent;
    Steps := Steps + 1;
  end;
end;

function SymbolsDeclare(var Table: TSymbolTable;
  ScopeId: TSymbolScopeId; NameOffset, NameLength: LongInt;
  Kind: TSymbolKind; DeclarationOffset: LongInt;
  var SymbolId: TSymbolId): Boolean;
var
  NewId, LastId: TSymbolId;
begin
  SymbolsDeclare := False;
  SymbolId := KISTOCHKA_NO_SYMBOL;
  if Table.Error <> seNone then
    Exit;

  if not IsValidScope(Table, ScopeId) then
  begin
    SetError(Table, seBadScope);
    Exit;
  end;

  if not IsValidNameSpan(Table, NameOffset, NameLength) then
  begin
    SetError(Table, seBadNameSpan);
    Exit;
  end;

  if (DeclarationOffset < 0) or
     (DeclarationOffset > Table.SourceLength) then
  begin
    SetError(Table, seBadDeclarationOffset);
    Exit;
  end;

  if SymbolsLookupLocal(Table, ScopeId, NameOffset, NameLength) <>
     KISTOCHKA_NO_SYMBOL then
  begin
    SetError(Table, seDuplicateName);
    Exit;
  end;

  if Table.SymbolCount >= KISTOCHKA_SYMBOL_MAX_SYMBOLS then
  begin
    SetError(Table, seSymbolCapacity);
    Exit;
  end;

  NewId := Table.SymbolCount;
  Table.Symbols[NewId].NameOffset := NameOffset;
  Table.Symbols[NewId].NameLength := NameLength;
  Table.Symbols[NewId].Kind := Kind;
  Table.Symbols[NewId].ScopeId := ScopeId;
  Table.Symbols[NewId].DeclarationOffset := DeclarationOffset;
  Table.Symbols[NewId].TypeKind := stUnknown;
  Table.Symbols[NewId].TypeSymbolId := KISTOCHKA_NO_SYMBOL;
  Table.Symbols[NewId].ConstantValue := 0;
  Table.Symbols[NewId].HasConstantValue := False;
  Table.Symbols[NewId].HasDefinition := False;
  Table.Symbols[NewId].NextInScope := KISTOCHKA_NO_SYMBOL;

  LastId := Table.Scopes[ScopeId].LastSymbol;
  if Table.Scopes[ScopeId].FirstSymbol = KISTOCHKA_NO_SYMBOL then
    Table.Scopes[ScopeId].FirstSymbol := NewId
  else
  begin
    if not IsValidSymbol(Table, LastId) or
       (Table.Symbols[LastId].NextInScope <> KISTOCHKA_NO_SYMBOL) then
    begin
      SetError(Table, seCorruptTable);
      Exit;
    end;
    Table.Symbols[LastId].NextInScope := NewId;
  end;
  Table.Scopes[ScopeId].LastSymbol := NewId;
  Table.SymbolCount := Table.SymbolCount + 1;

  SymbolId := NewId;
  SymbolsDeclare := True;
end;

function SymbolsGet(const Table: TSymbolTable; SymbolId: TSymbolId;
  var Value: TSymbol): Boolean;
begin
  SymbolsGet := IsValidSymbol(Table, SymbolId);
  if not SymbolsGet then
  begin
    Value.NameOffset := 0;
    Value.NameLength := 0;
    Value.TypeKind := stUnknown;
    Value.TypeSymbolId := KISTOCHKA_NO_SYMBOL;
    Value.ScopeId := KISTOCHKA_NO_SCOPE;
    Value.DeclarationOffset := 0;
    Value.ConstantValue := 0;
    Value.HasConstantValue := False;
    Value.HasDefinition := False;
    Value.NextInScope := KISTOCHKA_NO_SYMBOL;
    Exit;
  end;
  Value := Table.Symbols[SymbolId];
end;

function SymbolsSetType(var Table: TSymbolTable; SymbolId: TSymbolId;
  TypeKind: TSymbolTypeKind; TypeSymbolId: TSymbolId): Boolean;
begin
  SymbolsSetType := False;
  if Table.Error <> seNone then
    Exit;
  if not IsValidSymbol(Table, SymbolId) then
  begin
    SetError(Table, seCorruptTable);
    Exit;
  end;
  if Table.Symbols[SymbolId].TypeKind <> stUnknown then
  begin
    SetError(Table, seTypeAlreadySet);
    Exit;
  end;
  if TypeKind = stUnknown then
  begin
    SetError(Table, seBadType);
    Exit;
  end;
  if TypeKind = stNamed then
  begin
    if not IsValidSymbol(Table, TypeSymbolId) or
       (Table.Symbols[TypeSymbolId].Kind <> skType) then
    begin
      SetError(Table, seBadType);
      Exit;
    end;
    if TypeReferenceWouldCycle(Table, SymbolId, TypeSymbolId) then
    begin
      SetError(Table, seTypeCycle);
      Exit;
    end;
  end
  else if TypeSymbolId <> KISTOCHKA_NO_SYMBOL then
  begin
    SetError(Table, seBadType);
    Exit;
  end;

  Table.Symbols[SymbolId].TypeKind := TypeKind;
  Table.Symbols[SymbolId].TypeSymbolId := TypeSymbolId;
  SymbolsSetType := True;
end;

function SymbolsSetConstantValue(var Table: TSymbolTable;
  SymbolId: TSymbolId; Value: QWord): Boolean;
begin
  SymbolsSetConstantValue := False;
  if Table.Error <> seNone then
    Exit;
  if not IsValidSymbol(Table, SymbolId) then
  begin
    SetError(Table, seCorruptTable);
    Exit;
  end;
  if Table.Symbols[SymbolId].Kind <> skConstant then
  begin
    SetError(Table, seNotConstant);
    Exit;
  end;
  if Table.Symbols[SymbolId].HasConstantValue then
  begin
    SetError(Table, seDuplicateName);
    Exit;
  end;
  Table.Symbols[SymbolId].ConstantValue := Value;
  Table.Symbols[SymbolId].HasConstantValue := True;
  SymbolsSetConstantValue := True;
end;

function SymbolsMarkDefined(var Table: TSymbolTable;
  SymbolId: TSymbolId): Boolean;
begin
  SymbolsMarkDefined := False;
  if Table.Error <> seNone then
    Exit;
  if not IsValidSymbol(Table, SymbolId) then
  begin
    SetError(Table, seCorruptTable);
    Exit;
  end;
  if not (Table.Symbols[SymbolId].Kind in [skProcedure, skFunction]) then
  begin
    SetError(Table, seNotRoutine);
    Exit;
  end;
  if Table.Symbols[SymbolId].HasDefinition then
  begin
    SetError(Table, seDuplicateName);
    Exit;
  end;
  Table.Symbols[SymbolId].HasDefinition := True;
  SymbolsMarkDefined := True;
end;

function SymbolsValidate(const Table: TSymbolTable): Boolean;
var
  Seen: array[0..KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1] of Boolean;
  I, J, Steps, SeenCount: LongInt;
  CurrentScope: TSymbolScopeId;
  CurrentSymbol, PreviousSymbol: TSymbolId;
begin
  SymbolsValidate := False;
  if (Table.Error <> seNone) or
     (Table.ScopeCount < 0) or
     (Table.ScopeCount > KISTOCHKA_SYMBOL_MAX_SCOPES) or
     (Table.SymbolCount < 0) or
     (Table.SymbolCount > KISTOCHKA_SYMBOL_MAX_SYMBOLS) or
     (Table.SourceLength < 0) or
     ((Table.SourceLength > 0) and (Table.Source = nil)) then
    Exit;

  for I := 0 to KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1 do
    Seen[I] := False;

  for I := 0 to Table.ScopeCount - 1 do
  begin
    if Table.Scopes[I].Parent <> KISTOCHKA_NO_SCOPE then
    begin
      if not IsValidScope(Table, Table.Scopes[I].Parent) or
         (Table.Scopes[I].Parent = I) or
         (Table.Scopes[I].Depth <>
          Table.Scopes[Table.Scopes[I].Parent].Depth + 1) then
        Exit;
    end
    else if Table.Scopes[I].Depth <> 0 then
      Exit;

    CurrentScope := I;
    Steps := 0;
    while CurrentScope <> KISTOCHKA_NO_SCOPE do
    begin
      if not IsValidScope(Table, CurrentScope) or
         (Steps >= Table.ScopeCount) then
        Exit;
      CurrentScope := Table.Scopes[CurrentScope].Parent;
      Steps := Steps + 1;
    end;

    CurrentSymbol := Table.Scopes[I].FirstSymbol;
    PreviousSymbol := KISTOCHKA_NO_SYMBOL;
    Steps := 0;
    while CurrentSymbol <> KISTOCHKA_NO_SYMBOL do
    begin
      if not IsValidSymbol(Table, CurrentSymbol) or
         (Steps >= Table.SymbolCount) or Seen[CurrentSymbol] then
        Exit;
      if Table.Symbols[CurrentSymbol].ScopeId <> I then
        Exit;
      if not IsValidNameSpan(Table, Table.Symbols[CurrentSymbol].NameOffset,
        Table.Symbols[CurrentSymbol].NameLength) then
        Exit;
      Seen[CurrentSymbol] := True;
      PreviousSymbol := CurrentSymbol;
      CurrentSymbol := Table.Symbols[CurrentSymbol].NextInScope;
      Steps := Steps + 1;
    end;

    if PreviousSymbol <> Table.Scopes[I].LastSymbol then
      Exit;
  end;

  SeenCount := 0;
  for I := 0 to Table.SymbolCount - 1 do
  begin
    if not Seen[I] then
      Exit;
    Inc(SeenCount);
    if Table.Symbols[I].HasConstantValue and
       (Table.Symbols[I].Kind <> skConstant) then
      Exit;
    if Table.Symbols[I].HasDefinition and
       not (Table.Symbols[I].Kind in [skProcedure, skFunction]) then
      Exit;
    if Table.Symbols[I].TypeKind = stNamed then
    begin
      if not IsValidSymbol(Table, Table.Symbols[I].TypeSymbolId) or
         (Table.Symbols[Table.Symbols[I].TypeSymbolId].Kind <> skType) or
         TypeReferenceWouldCycle(Table, I, Table.Symbols[I].TypeSymbolId) then
        Exit;
    end
    else if Table.Symbols[I].TypeSymbolId <> KISTOCHKA_NO_SYMBOL then
      Exit;
    for J := I + 1 to Table.SymbolCount - 1 do
      if (Table.Symbols[I].ScopeId = Table.Symbols[J].ScopeId) and
         NameEquals(Table, Table.Symbols[I], Table.Symbols[J].NameOffset,
           Table.Symbols[J].NameLength) then
        Exit;
  end;

  SymbolsValidate := SeenCount = Table.SymbolCount;
end;

end.
