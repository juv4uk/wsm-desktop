{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: фіксована таблиця символів для Pascal-підмножини.

  Pascal-імена нечутливі до ASCII-регістру. Вкладена область може
  затінити зовнішнє ім'я, але дубль у тій самій області заборонений.
  Жодних динамічних рядків, heap-алокацій або SysUtils.
}
unit kistochka_symbols;

{$mode objfpc}{$H-}{$J-}

interface

const
  KISTOCHKA_SYMBOL_MAX_SCOPES = 128;
  KISTOCHKA_SYMBOL_MAX_SYMBOLS = 2048;
  KISTOCHKA_SYMBOL_MAX_NAME = 63;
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

  TSymbolError = (
    seNone,
    seBadName,
    seNameTooLong,
    seBadScope,
    seScopeCapacity,
    seSymbolCapacity,
    seDuplicateName,
    seBadDeclarationOffset,
    seNotRoutine,
    seCorruptTable
  );

  TSymbolName = array[0..KISTOCHKA_SYMBOL_MAX_NAME - 1] of Char;

  TSymbol = record
    Name: TSymbolName;
    NameLength: LongInt;
    Kind: TSymbolKind;
    ScopeId: TSymbolScopeId;
    DeclarationOffset: LongInt;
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
    Scopes: array[0..KISTOCHKA_SYMBOL_MAX_SCOPES - 1] of TSymbolScope;
    Symbols: array[0..KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1] of TSymbol;
    ScopeCount: LongInt;
    SymbolCount: LongInt;
    Error: TSymbolError;
  end;

procedure SymbolsInit(var Table: TSymbolTable);

function SymbolsCreateScope(var Table: TSymbolTable;
  ParentScope: TSymbolScopeId): TSymbolScopeId;

function SymbolsDeclare(var Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar; NameLength: LongInt;
  Kind: TSymbolKind; DeclarationOffset: LongInt;
  out SymbolId: TSymbolId): Boolean;

function SymbolsLookupLocal(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar;
  NameLength: LongInt): TSymbolId;

function SymbolsLookup(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar;
  NameLength: LongInt): TSymbolId;

function SymbolsGet(const Table: TSymbolTable; SymbolId: TSymbolId;
  out Value: TSymbol): Boolean;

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
  Result := (ScopeId >= 0) and (ScopeId < Table.ScopeCount);
end;

function IsValidSymbol(const Table: TSymbolTable;
  SymbolId: TSymbolId): Boolean;
begin
  Result := (SymbolId >= 0) and (SymbolId < Table.SymbolCount);
end;

function FoldAscii(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := Chr(Ord(C) - Ord('A') + Ord('a'))
  else
    Result := C;
end;

function IsNameStart(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or
    ((C >= 'A') and (C <= 'Z')) or (C = '_');
end;

function IsNamePart(C: Char): Boolean;
begin
  Result := IsNameStart(C) or ((C >= '0') and (C <= '9'));
end;

function IsValidName(Name: PChar; NameLength: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (Name = nil) or (NameLength <= 0) or
     (NameLength > KISTOCHKA_SYMBOL_MAX_NAME) then
    Exit;
  if not IsNameStart(Name[0]) then
    Exit;
  for I := 1 to NameLength - 1 do
    if not IsNamePart(Name[I]) then
      Exit;
  Result := True;
end;

function NameEquals(const Stored: TSymbol; Name: PChar;
  NameLength: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (Name = nil) or (Stored.NameLength <> NameLength) then
    Exit;
  for I := 0 to NameLength - 1 do
    if FoldAscii(Stored.Name[I]) <> FoldAscii(Name[I]) then
      Exit;
  Result := True;
end;

procedure SymbolsInit(var Table: TSymbolTable);
var
  I: LongInt;
begin
  Table.ScopeCount := 0;
  Table.SymbolCount := 0;
  Table.Error := seNone;

  for I := 0 to KISTOCHKA_SYMBOL_MAX_SCOPES - 1 do
  begin
    Table.Scopes[I].Parent := KISTOCHKA_NO_SCOPE;
    Table.Scopes[I].Depth := 0;
    Table.Scopes[I].FirstSymbol := KISTOCHKA_NO_SYMBOL;
    Table.Scopes[I].LastSymbol := KISTOCHKA_NO_SYMBOL;
  end;

  for I := 0 to KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1 do
  begin
    Table.Symbols[I].NameLength := 0;
    Table.Symbols[I].ScopeId := KISTOCHKA_NO_SCOPE;
    Table.Symbols[I].DeclarationOffset := 0;
    Table.Symbols[I].HasDefinition := False;
    Table.Symbols[I].NextInScope := KISTOCHKA_NO_SYMBOL;
  end;
end;

function SymbolsCreateScope(var Table: TSymbolTable;
  ParentScope: TSymbolScopeId): TSymbolScopeId;
var
  ScopeId: TSymbolScopeId;
begin
  Result := KISTOCHKA_NO_SCOPE;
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
  Result := ScopeId;
end;

function SymbolsLookupLocal(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar;
  NameLength: LongInt): TSymbolId;
var
  Current: TSymbolId;
  Steps: LongInt;
begin
  Result := KISTOCHKA_NO_SYMBOL;
  if not IsValidScope(Table, ScopeId) or (Name = nil) or
     (NameLength <= 0) or (NameLength > KISTOCHKA_SYMBOL_MAX_NAME) then
    Exit;

  Current := Table.Scopes[ScopeId].FirstSymbol;
  Steps := 0;
  while Current <> KISTOCHKA_NO_SYMBOL do
  begin
    if not IsValidSymbol(Table, Current) or
       (Steps >= Table.SymbolCount) then
      Exit;
    if NameEquals(Table.Symbols[Current], Name, NameLength) then
    begin
      Result := Current;
      Exit;
    end;
    Current := Table.Symbols[Current].NextInScope;
    Steps := Steps + 1;
  end;
end;

function SymbolsLookup(const Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar;
  NameLength: LongInt): TSymbolId;
var
  CurrentScope: TSymbolScopeId;
  Steps: LongInt;
begin
  Result := KISTOCHKA_NO_SYMBOL;
  if not IsValidScope(Table, ScopeId) then
    Exit;

  CurrentScope := ScopeId;
  Steps := 0;
  while CurrentScope <> KISTOCHKA_NO_SCOPE do
  begin
    if not IsValidScope(Table, CurrentScope) or
       (Steps >= Table.ScopeCount) then
      Exit;
    Result := SymbolsLookupLocal(Table, CurrentScope, Name, NameLength);
    if Result <> KISTOCHKA_NO_SYMBOL then
      Exit;
    CurrentScope := Table.Scopes[CurrentScope].Parent;
    Steps := Steps + 1;
  end;
end;

function SymbolsDeclare(var Table: TSymbolTable;
  ScopeId: TSymbolScopeId; Name: PChar; NameLength: LongInt;
  Kind: TSymbolKind; DeclarationOffset: LongInt;
  out SymbolId: TSymbolId): Boolean;
var
  NewId, LastId: TSymbolId;
  I: LongInt;
begin
  Result := False;
  SymbolId := KISTOCHKA_NO_SYMBOL;
  if Table.Error <> seNone then
    Exit;

  if not IsValidScope(Table, ScopeId) then
  begin
    SetError(Table, seBadScope);
    Exit;
  end;

  if (Name = nil) or (NameLength <= 0) then
  begin
    SetError(Table, seBadName);
    Exit;
  end;

  if NameLength > KISTOCHKA_SYMBOL_MAX_NAME then
  begin
    SetError(Table, seNameTooLong);
    Exit;
  end;

  if not IsValidName(Name, NameLength) then
  begin
    SetError(Table, seBadName);
    Exit;
  end;

  if DeclarationOffset < 0 then
  begin
    SetError(Table, seBadDeclarationOffset);
    Exit;
  end;

  if SymbolsLookupLocal(Table, ScopeId, Name, NameLength) <>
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
  Table.Symbols[NewId].NameLength := NameLength;
  for I := 0 to KISTOCHKA_SYMBOL_MAX_NAME - 1 do
    Table.Symbols[NewId].Name[I] := #0;
  for I := 0 to NameLength - 1 do
    Table.Symbols[NewId].Name[I] := Name[I];
  Table.Symbols[NewId].Kind := Kind;
  Table.Symbols[NewId].ScopeId := ScopeId;
  Table.Symbols[NewId].DeclarationOffset := DeclarationOffset;
  Table.Symbols[NewId].HasDefinition := False;
  Table.Symbols[NewId].NextInScope := KISTOCHKA_NO_SYMBOL;

  Table.SymbolCount := Table.SymbolCount + 1;
  LastId := Table.Scopes[ScopeId].LastSymbol;
  if Table.Scopes[ScopeId].FirstSymbol = KISTOCHKA_NO_SYMBOL then
    Table.Scopes[ScopeId].FirstSymbol := NewId
  else
  begin
    if not IsValidSymbol(Table, LastId) or
       (Table.Symbols[LastId].NextInScope <> KISTOCHKA_NO_SYMBOL) then
    begin
      SetError(Table, seCorruptTable);
      Dec(Table.SymbolCount);
      Exit;
    end;
    Table.Symbols[LastId].NextInScope := NewId;
  end;
  Table.Scopes[ScopeId].LastSymbol := NewId;

  SymbolId := NewId;
  Result := True;
end;

function SymbolsGet(const Table: TSymbolTable; SymbolId: TSymbolId;
  out Value: TSymbol): Boolean;
var
  I: LongInt;
begin
  Result := IsValidSymbol(Table, SymbolId);
  if not Result then
  begin
    Value.NameLength := 0;
    Value.ScopeId := KISTOCHKA_NO_SCOPE;
    Value.DeclarationOffset := 0;
    Value.NextInScope := KISTOCHKA_NO_SYMBOL;
    Exit;
  end;

  Value := Table.Symbols[SymbolId];
  for I := 0 to KISTOCHKA_SYMBOL_MAX_NAME - 1 do
    if I >= Value.NameLength then
      Value.Name[I] := #0;
end;
function SymbolsMarkDefined(var Table: TSymbolTable;
  SymbolId: TSymbolId): Boolean;
begin
  Result := False;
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
  Result := True;
end;



function SymbolsValidate(const Table: TSymbolTable): Boolean;
var
  Seen: array[0..KISTOCHKA_SYMBOL_MAX_SYMBOLS - 1] of Boolean;
  I, J, Steps, SeenCount: LongInt;
  CurrentScope: TSymbolScopeId;
  CurrentSymbol, PreviousSymbol: TSymbolId;
begin
  Result := False;
  if (Table.Error <> seNone) or
     (Table.ScopeCount < 0) or
     (Table.ScopeCount > KISTOCHKA_SYMBOL_MAX_SCOPES) or
     (Table.SymbolCount < 0) or
     (Table.SymbolCount > KISTOCHKA_SYMBOL_MAX_SYMBOLS) then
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
      if not IsValidName(@Table.Symbols[CurrentSymbol].Name[0],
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
    if Table.Symbols[I].HasDefinition and
       not (Table.Symbols[I].Kind in [skProcedure, skFunction]) then
      Exit;
    Inc(SeenCount);
    for J := I + 1 to Table.SymbolCount - 1 do
      if (Table.Symbols[I].ScopeId = Table.Symbols[J].ScopeId) and
         NameEquals(Table.Symbols[I], @Table.Symbols[J].Name[0],
           Table.Symbols[J].NameLength) then
        Exit;
  end;

  Result := SeenCount = Table.SymbolCount;
end;

end.
