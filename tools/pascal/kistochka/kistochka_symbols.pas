{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Таблиця символів Кісточки.

  Навіщо. Дерево розбору каже, ЩО написано; таблиця символів каже, ЩО
  ЦЕ ЗНАЧИТЬ. Без неї «x := 1» не відрізнити від «y := 1», а перевірка
  типів не має де взяти тип імені.

  Області видимості — стек. Кожна тримає ланцюжок символів і покажчик
  на батьківську. Пошук іде від поточної вгору, і перший знайдений
  виграє: так внутрішня область перекриває зовнішню, як у Pascal.

  Ім'я не копіюється: зсув і довжина в джерелі, як у лексері й дереві.
  Порівняння — по вмісту буфера, а не по покажчику.

  Символ пам'ятає вузол, з якого він постав: перевірка типів братиме
  тип саме звідти, а не з окремої копії, яка могла б розійтися.
}
unit kistochka_symbols;

{$mode objfpc}{$H+}

interface

uses
  kistochka_ast;

type
  TSymbolKind = (
    skConst, skType, skVar, skProcedure, skFunction, skParam
  );

  TSymbolId = LongInt;   { 1-based; 0 = немає }

  TSymbol = record
    Kind: TSymbolKind;
    NameOff: LongInt;
    NameLen: LongInt;
    DeclNode: TNodeId;   { вузол оголошення в дереві }
    TypeNode: TNodeId;   { вузол типу, якщо є }
    Next: TSymbolId;     { наступний у тій самій області }
    Scope: LongInt;      { індекс області, де оголошено }
  end;

  TSymbolTable = record
    Symbols: array of TSymbol;
    Scopes: array of TSymbolId;   { голова ланцюжка кожної області }
    Parents: array of LongInt;    { батьківська область, -1 = корінь }
  end;

  TSymResult = (srOk, srDuplicate, srNoScope);

const
  NoSymbol: TSymbolId = 0;

procedure SymInit(var T: TSymbolTable);
function SymPushScope(var T: TSymbolTable): LongInt;
procedure SymPopScope(var T: TSymbolTable);
function SymDepth(const T: TSymbolTable): LongInt;
function SymCurrentScope(const T: TSymbolTable): LongInt;
function SymCount(const T: TSymbolTable): LongInt;

{ Оголосити в поточній області. Дублікат у ТІЙ САМІЙ області —
  помилка; у зовнішній — нормальне перекриття. }
function SymDeclare(var T: TSymbolTable; Kind: TSymbolKind;
  NameOff, NameLen: LongInt; DeclNode, TypeNode: TNodeId;
  const Source: PChar): TSymResult;

{ Пошук від поточної області вгору. }
function SymLookup(const T: TSymbolTable; NameOff, NameLen: LongInt;
  const Source: PChar): TSymbolId;
function SymGet(const T: TSymbolTable; Id: TSymbolId): TSymbol;

{ Заповнити таблицю з дерева: обходить ланцюжок оголошень верхнього
  рівня і кладе кожне ім'я. Тіло програми в ланцюжку теж є, але воно
  не оголошення — пропускаємо за видом вузла. }
function SymBuildFromAst(var T: TSymbolTable; const A: TAst;
  const Source: PChar; out Duplicates: LongInt): LongInt;

function SymKindName(Kind: TSymbolKind): PChar;

implementation

procedure SymInit(var T: TSymbolTable);
begin
  SetLength(T.Symbols, 0);
  SetLength(T.Scopes, 0);
  SetLength(T.Parents, 0);
  { Корінь завжди є: інакше перший SymDeclare не мав би куди писати. }
  SymPushScope(T);
end;

function SymPushScope(var T: TSymbolTable): LongInt;
var
  Parent: LongInt;
begin
  if Length(T.Scopes) = 0 then
    Parent := -1
  else
    Parent := High(T.Scopes);
  SetLength(T.Scopes, Length(T.Scopes) + 1);
  SetLength(T.Parents, Length(T.Parents) + 1);
  T.Scopes[High(T.Scopes)] := NoSymbol;
  T.Parents[High(T.Parents)] := Parent;
  Result := High(T.Scopes);
end;

procedure SymPopScope(var T: TSymbolTable);
begin
  if Length(T.Scopes) <= 1 then
    Exit;   { корінь не знімаємо }
  SetLength(T.Scopes, Length(T.Scopes) - 1);
  SetLength(T.Parents, Length(T.Parents) - 1);
end;

function SymDepth(const T: TSymbolTable): LongInt;
begin
  Result := Length(T.Scopes);
end;

function SymCurrentScope(const T: TSymbolTable): LongInt;
begin
  Result := High(T.Scopes);
end;

function SymCount(const T: TSymbolTable): LongInt;
begin
  Result := Length(T.Symbols);
end;

{ Pascal identifiers are ASCII case-insensitive. Fold only A..Z:
  UTF-8 bytes outside ASCII remain byte-exact and are never locale-folded. }
function FoldAscii(C: Char): Char; inline;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := Chr(Ord(C) + Ord('a') - Ord('A'))
  else
    Result := C;
end;

function SameName(const Source: PChar; AOff, ALen, BOff, BLen: LongInt): Boolean;
var
  I: LongInt;
begin
  if ALen <> BLen then
    Exit(False);
  for I := 0 to ALen - 1 do
    if FoldAscii(Source[AOff + I]) <> FoldAscii(Source[BOff + I]) then
      Exit(False);
  Result := True;
end;

function SymDeclare(var T: TSymbolTable; Kind: TSymbolKind;
  NameOff, NameLen: LongInt; DeclNode, TypeNode: TNodeId;
  const Source: PChar): TSymResult;
var
  Scope: LongInt;
  Cur: TSymbolId;
  S: TSymbol;
begin
  if Length(T.Scopes) = 0 then
    Exit(srNoScope);
  Scope := High(T.Scopes);

  { Дублікат шукаємо лише в поточній області: перекриття зовнішньої
    імені — це нормальна Pascal-семантика, а не помилка. }
  Cur := T.Scopes[Scope];
  while Cur <> NoSymbol do
  begin
    if SameName(Source, NameOff, NameLen,
      T.Symbols[Cur - 1].NameOff, T.Symbols[Cur - 1].NameLen) then
    begin
      { Оголошення в interface і тіло в implementation — це НЕ дублікат,
        а звичайна пара Pascal. Дублікатом вважаємо лише те саме в
        тій самій секції. }
      if (Kind in [skProcedure, skFunction]) and
         (T.Symbols[Cur - 1].Kind in [skProcedure, skFunction]) then
        Exit(srOk);
      Exit(srDuplicate);
    end;
    Cur := T.Symbols[Cur - 1].Next;
  end;

  FillChar(S, SizeOf(S), 0);
  S.Kind := Kind;
  S.NameOff := NameOff;
  S.NameLen := NameLen;
  S.DeclNode := DeclNode;
  S.TypeNode := TypeNode;
  S.Scope := Scope;
  S.Next := T.Scopes[Scope];

  SetLength(T.Symbols, Length(T.Symbols) + 1);
  T.Symbols[High(T.Symbols)] := S;
  T.Scopes[Scope] := Length(T.Symbols);
  Result := srOk;
end;

function SymLookup(const T: TSymbolTable; NameOff, NameLen: LongInt;
  const Source: PChar): TSymbolId;
var
  Scope: LongInt;
  Cur: TSymbolId;
begin
  Result := NoSymbol;
  if Length(T.Scopes) = 0 then
    Exit;
  Scope := High(T.Scopes);
  while Scope >= 0 do
  begin
    Cur := T.Scopes[Scope];
    while Cur <> NoSymbol do
    begin
      if SameName(Source, NameOff, NameLen,
        T.Symbols[Cur - 1].NameOff, T.Symbols[Cur - 1].NameLen) then
        Exit(Cur);
      Cur := T.Symbols[Cur - 1].Next;
    end;
    Scope := T.Parents[Scope];
  end;
end;

function SymGet(const T: TSymbolTable; Id: TSymbolId): TSymbol;
begin
  if (Id < 1) or (Id > Length(T.Symbols)) then
  begin
    FillChar(Result, SizeOf(Result), 0);
    Exit;
  end;
  Result := T.Symbols[Id - 1];
end;

function SymBuildFromAst(var T: TSymbolTable; const A: TAst;
  const Source: PChar; out Duplicates: LongInt): LongInt;
var
  Id, NameId, TypeId, ParamId, PName: TNodeId;
  N, NameNode, PNode, PN: TNode;
  Kind: TSymbolKind;
  Declared: LongInt;
begin
  Duplicates := 0;
  Declared := 0;
  Id := A.Root;
  while Id <> NoNode do
  begin
    N := AstNode(A, Id);
    case N.Kind of
      nkConstDecl: begin Kind := skConst; NameId := N.Left; TypeId := N.Right; end;
      nkTypeDecl:  begin Kind := skType; NameId := N.Left; TypeId := N.Right; end;
      nkVarDecl:   begin Kind := skVar; NameId := N.Left; TypeId := N.Right; end;
      nkRoutineDecl:
        begin
          if N.Value = 1 then Kind := skFunction else Kind := skProcedure;
          NameId := N.Left;
          TypeId := N.Right;
          { Параметри — у власну область: без цього тіло функції не
            бачить власних аргументів і «Add := A + B» дає два «невідоме
            ім'я». }
          SymPushScope(T);
          ParamId := N.Params;
          while ParamId <> NoNode do
          begin
            PNode := AstNode(A, ParamId);
            PName := PNode.Left;
            while PName <> NoNode do
            begin
              PN := AstNode(A, PName);
              if PN.Kind = nkIdentifier then
                if SymDeclare(T, skParam, PN.NameOff, PN.NameLen,
                  ParamId, PNode.Right, Source) = srDuplicate then
                  Inc(Duplicates);
              PName := PN.Next;
            end;
            ParamId := PNode.Next;
          end;
          SymPopScope(T);
        end;
    else
      Kind := skVar;
      NameId := NoNode;
      TypeId := NoNode;
    end;

    { var x, y: LongInt — імена ланцюжком, кожне окремий символ. }
    while NameId <> NoNode do
    begin
      NameNode := AstNode(A, NameId);
      if NameNode.Kind = nkIdentifier then
      begin
        if SymDeclare(T, Kind, NameNode.NameOff, NameNode.NameLen,
          Id, TypeId, Source) = srDuplicate then
          Inc(Duplicates)
        else
          Inc(Declared);
      end;
      NameId := NameNode.Next;
    end;

    Id := N.Next;
  end;
  Result := Declared;
end;

function SymKindName(Kind: TSymbolKind): PChar;
begin
  case Kind of
    skConst: Result := 'const';
    skType: Result := 'type';
    skVar: Result := 'var';
    skProcedure: Result := 'procedure';
    skFunction: Result := 'function';
  else
    Result := 'param';
  end;
end;

end.
