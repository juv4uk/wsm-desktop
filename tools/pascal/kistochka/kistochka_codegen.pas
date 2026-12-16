{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Генерація коду Кісточки.

  Ціль — Free Pascal, а не машинний код. І це не компроміс, а вибір із
  перевагою: згенерований текст можна СКОМПІЛЮВАТИ й ПОРІВНЯТИ з
  вихідною програмою. Компілятор, який генерує машинний код, доводить
  себе лише власними тестами; цей доводить себе чужим компілятором.

  Що генерується:
    const / type / var   — оголошення;
    procedure / function — підпрограми з тілом;
    присвоєння, if, while, repeat, begin..end — оператори;
    цілі, символи, булеві, арифметика, порівняння — вирази.

  Дужки ставимо ЗАВЖДИ навколо бінарних вузлів. Це робить вивід
  потворним, але однозначним: пріоритет не залежить від того, чи
  правильно я запам'ятав таблицю пріоритетів Pascal.

  Чого не вмію — кажу прямо: виклики, поля записів, індексація масивів
  і case дають коментар у виводі, а не мовчазно неправильний код.
}
unit kistochka_codegen;

{$mode objfpc}{$H+}

interface

uses
  kistochka_ast, kistochka_symbols, kistochka_lexer;

type
  PCodeBuffer = ^TCodeBuffer;
  TCodeBuffer = record
    Text: PChar;
    Length: LongInt;
    Capacity: LongInt;
    Overflow: Boolean;
  end;

  TCodeGen = record
    Buf: TCodeBuffer;
    Ast: PAst;
    Source: PChar;
    Indent: LongInt;
    Unsupported: LongInt;   { скільки вузлів не змогли згенерувати }
    OwnLimit: LongInt;      { зсуви >= цього — з підключених юнітів }
    LastSection: Char;      { 'v' var, 'c' const, 't' type, #0 — жодного }
  end;

procedure CgInit(var G: TCodeGen; Ast: PAst; const Source: PChar;
  Buf: PCodeBuffer);
procedure CgEmit(var G: TCodeGen; const S: string);
procedure CgSetOwnLimit(var G: TCodeGen; Limit: LongInt);

function CgGenerate(var G: TCodeGen): Boolean;
function CgUnsupportedCount(const G: TCodeGen): LongInt;

implementation

procedure BufInit(var B: TCodeBuffer; Storage: PChar; Capacity: LongInt);
begin
  B.Text := Storage;
  B.Length := 0;
  B.Capacity := Capacity;
  B.Overflow := False;
  if Capacity > 0 then
    Storage[0] := #0;
end;

procedure BufAdd(var B: TCodeBuffer; const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
  begin
    if B.Length + 1 >= B.Capacity then
    begin
      B.Overflow := True;
      Exit;
    end;
    B.Text[B.Length] := S[I];
    Inc(B.Length);
    B.Text[B.Length] := #0;
  end;
end;

procedure CgInit(var G: TCodeGen; Ast: PAst; const Source: PChar;
  Buf: PCodeBuffer);
begin
  G.Ast := Ast;
  G.Source := Source;
  G.Indent := 0;
  G.Unsupported := 0;
  G.LastSection := #0;
  BufInit(G.Buf, Buf^.Text, Buf^.Capacity);
end;

procedure CgEmit(var G: TCodeGen; const S: string);
begin
  BufAdd(G.Buf, S);
end;

procedure EmitIndent(var G: TCodeGen);
var
  I: LongInt;
begin
  for I := 1 to G.Indent do
    CgEmit(G, '  ');
end;

function NodeName(const G: TCodeGen; Id: TNodeId): string;
var
  N: TNode;
  I: LongInt;
begin
  Result := '';
  if G.Ast = nil then
    Exit;
  N := AstNode(G.Ast^, Id);
  for I := 0 to N.NameLen - 1 do
    Result := Result + G.Source[N.NameOff + I];
end;

function Expr(var G: TCodeGen; Id: TNodeId): string; forward;
function ArgsText(var G: TCodeGen; Id: TNodeId): string; forward;
function ParamsText(var G: TCodeGen; Id: TNodeId): string; forward;
function TypeText(var G: TCodeGen; Id: TNodeId): string; forward;

function BinOp(Kind: TNodeKind): string;
begin
  case Kind of
    nkAdd: Result := ' + ';
    nkSub: Result := ' - ';
    nkMul: Result := ' * ';
    nkIntDiv: Result := ' div ';
    nkMod: Result := ' mod ';
    nkAnd: Result := ' and ';
    nkOr: Result := ' or ';
    nkXor: Result := ' xor ';
    nkShl: Result := ' shl ';
    nkShr: Result := ' shr ';
    nkEq: Result := ' = ';
    nkNe: Result := ' <> ';
    nkLt: Result := ' < ';
    nkLe: Result := ' <= ';
    nkGt: Result := ' > ';
  else
    Result := ' >= ';
  end;
end;

function ParamsText(var G: TCodeGen; Id: TNodeId): string;
var
  Cur, NameId: TNodeId;
  N, NameNode: TNode;
  Names: string;
begin
  if Id = NoNode then
    Exit('');
  Result := '(';
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(G.Ast^, Cur);
    Names := '';
    NameId := N.Left;
    while NameId <> NoNode do
    begin
      NameNode := AstNode(G.Ast^, NameId);
      if Names <> '' then
        Names := Names + ', ';
      Names := Names + NodeName(G, NameId);
      NameId := NameNode.Next;
    end;
    if Result <> '(' then
      Result := Result + '; ';
    Result := Result + Names + ': ' + TypeText(G, N.Right);
    Cur := N.Next;
  end;
  Result := Result + ')';
end;

function ArgsText(var G: TCodeGen; Id: TNodeId): string;
var
  Cur: TNodeId;
  N: TNode;
begin
  if Id = NoNode then
    Exit('');
  Result := '(';
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(G.Ast^, Cur);
    if Result <> '(' then
      Result := Result + ', ';
    Result := Result + Expr(G, Cur);
    Cur := N.Next;
  end;
  Result := Result + ')';
end;

function Expr(var G: TCodeGen; Id: TNodeId): string;
var
  N: TNode;
  V, V2: LongInt;
begin
  Result := '';
  if (G.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(G.Ast^, Id);
  { Оголошення з ПІДКЛЮЧЕНОГО ЮНІТА не друкуємо: програма бере їх через
    «uses», а не переписує собі. У таблицю символів вони вже потрапили.
    Ім'я лежить у N.Left — зсув самого вузла тут завжди 0. }
  case N.Kind of
    nkInteger:
      begin
        V := LongInt(N.Value);
        Str(V, Result);
      end;
    nkCharacter:
      begin
        { Раніше друкувались рівно дві цифри, тому код 123 псувався.
          Тепер будь-який код виводиться як є. }
        V2 := LongInt(N.Value);
        Str(V2, Result);
        Result := '#' + Result;
      end;
    nkTrue: Result := 'True';
    nkFalse: Result := 'False';
    nkNil: Result := 'nil';
    nkIdentifier: Result := NodeName(G, Id);
    nkField: Result := Expr(G, N.Left) + '.' + NodeName(G, N.Right);
    nkCaseRange: Result := Expr(G, N.Left) + '..' + Expr(G, N.Right);
    nkIndex: Result := Expr(G, N.Left) + '[' + Expr(G, N.Right) + ']';
    nkCall: Result := NodeName(G, N.Left) + ArgsText(G, N.Right);
    nkUnaryNot: Result := '(not ' + Expr(G, N.Left) + ')';
    nkUnaryMinus: Result := '(-' + Expr(G, N.Left) + ')';
    nkUnaryPlus: Result := Expr(G, N.Left);
    nkCast:
      begin
        case TTokenKind(LongInt(N.Value)) of
          tkByte: Result := 'Byte';
          tkWord: Result := 'Word';
          tkLongWord: Result := 'LongWord';
          tkQWord: Result := 'QWord';
          tkInt64: Result := 'Int64';
          tkPointer: Result := 'Pointer';
          tkPtrUInt: Result := 'PtrUInt';
          tkChar: Result := 'Char';
          tkBoolean: Result := 'Boolean';
        else
          Result := 'LongInt';
        end;
        Result := Result + '(' + Expr(G, N.Left) + ')';
      end;
    nkUnaryAt: Result := '@' + Expr(G, N.Left);
    nkAdd, nkSub, nkMul, nkIntDiv, nkMod, nkAnd, nkOr, nkXor,
    nkShl, nkShr, nkEq, nkNe, nkLt, nkLe, nkGt, nkGe:
      Result := '(' + Expr(G, N.Left) + BinOp(N.Kind) + Expr(G, N.Right) + ')';
  else
    begin
      Inc(G.Unsupported);
      Result := '{?}';
    end;
  end;
end;

function TypeText(var G: TCodeGen; Id: TNodeId): string;
var
  N, F, NameNode, B: TNode;
  FieldId, NameId: TNodeId;
  Names: string;
begin
  Result := 'LongInt';
  if (G.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(G.Ast^, Id);
  case N.Kind of
    nkTypeNamed:
      begin
        if N.NameLen > 0 then
          Result := NodeName(G, Id)
        else
          case TTokenKind(LongInt(N.Value)) of
            tkByte: Result := 'Byte';
            tkWord: Result := 'Word';
            tkLongWord: Result := 'LongWord';
            tkQWord: Result := 'QWord';
            tkLongInt: Result := 'LongInt';
            tkInt64: Result := 'Int64';
            tkBoolean: Result := 'Boolean';
            tkChar: Result := 'Char';
          else
            Result := 'Pointer';
          end;
      end;
    nkTypePointer:
      Result := '^' + TypeText(G, N.Left);
    nkTypeArray:
      begin
        B := AstNode(G.Ast^, N.Right);
        Result := 'array[' + Expr(G, B.Left) + '..' + Expr(G, B.Right) + '] of '
          + TypeText(G, N.Left);
      end;
    nkTypeRecord:
      begin
        Result := 'record ';
        FieldId := N.Left;
        while FieldId <> NoNode do
        begin
          F := AstNode(G.Ast^, FieldId);
          Names := '';
          NameId := F.Left;
          while NameId <> NoNode do
          begin
            NameNode := AstNode(G.Ast^, NameId);
            if Names <> '' then
              Names := Names + ', ';
            Names := Names + NodeName(G, NameId);
            NameId := NameNode.Next;
          end;
          Result := Result + Names + ': ' + TypeText(G, F.Right) + '; ';
          FieldId := F.Next;
        end;
        Result := Result + 'end';
      end;
  else
    begin
      Inc(G.Unsupported);
      Result := 'LongInt';
    end;
  end;
end;

procedure Stmt(var G: TCodeGen; Id: TNodeId); forward;

{ Гілка if. Обгортаємо в begin..end, якщо це не складений оператор:
  інакше «if c then x := 1;» + «else» дає «;» перед else, а це вже
  синтаксична помилка Pascal. Обгортка коштує два рядки й знімає
  цілий клас таких помилок. }
procedure Branch(var G: TCodeGen; Id: TNodeId; Trailing: Boolean); forward;

procedure StmtChain(var G: TCodeGen; Id: TNodeId);
var
  Cur: TNodeId;
  N: TNode;
begin
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(G.Ast^, Cur);
    { Оголошення — не оператори: вони вже надруковані в сигнатурі.
      Без цього в тіло потрапляв «{ не підтримано: }». }
    if (N.Kind <> nkVarDecl) and (N.Kind <> nkConstDecl) and
       (N.Kind <> nkTypeDecl) and (N.Kind <> nkRoutineDecl) then
      Stmt(G, Cur);
    Cur := N.Next;
  end;
end;

procedure Branch(var G: TCodeGen; Id: TNodeId; Trailing: Boolean);
var
  N: TNode;
begin
  if (G.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(G.Ast^, Id);
  if N.Kind = nkCompound then
  begin
    { Складена гілка теж мусить поважати Trailing: інакше після
      «end» стоїть «;», а далі «else» — і це вже не Pascal.
      Найпоширеніша конструкція мови, і вона не компілювалась. }
    EmitIndent(G);
    CgEmit(G, 'begin' + #10);
    Inc(G.Indent);
    StmtChain(G, N.Left);
    Dec(G.Indent);
    EmitIndent(G);
    if Trailing then
      CgEmit(G, 'end;' + #10)
    else
      CgEmit(G, 'end' + #10);
  end
  else
  begin
    EmitIndent(G);
    CgEmit(G, 'begin' + #10);
    Inc(G.Indent);
    Stmt(G, Id);
    Dec(G.Indent);
    EmitIndent(G);
    { «;» перед else — синтаксична помилка Pascal. Тому гілка, за якою
      йде else, друкується без крапки з комою. }
    if Trailing then
      CgEmit(G, 'end;' + #10)
    else
      CgEmit(G, 'end' + #10);
  end;
end;

procedure Stmt(var G: TCodeGen; Id: TNodeId);
var
  N, Br: TNode;
  BranchId, ConstId: TNodeId;
  Consts: string;
  AsmText: string;
  AsmI: LongInt;
begin
  if (G.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(G.Ast^, Id);
  { Тіло asm — виводимо як є: чужий синтаксис, FPC його зрозуміє.
    Ми лише перевірили білий список інструкцій. }
  if N.Kind = nkAsm then
  begin
    AsmText := '';
    for AsmI := 0 to N.NameLen - 1 do
      AsmText := AsmText + G.Source[N.NameOff + AsmI];
    EmitIndent(G);
    CgEmit(G, AsmText + ';' + #10);
    Exit;
  end;
  case N.Kind of
    nkAssign:
      begin
        EmitIndent(G);
        { Ціль може бути не іменем, а полем чи елементом: «p.X := 1».
          NodeName тут повертав порожнечу, і вивід був « := 1». }
        CgEmit(G, Expr(G, N.Left) + ' := ' + Expr(G, N.Right) + ';' + #10);
      end;

    nkCompound:
      begin
        EmitIndent(G);
        CgEmit(G, 'begin' + #10);
        Inc(G.Indent);
        StmtChain(G, N.Left);
        Dec(G.Indent);
        EmitIndent(G);
        CgEmit(G, 'end;' + #10);
      end;

    nkIf:
      begin
        EmitIndent(G);
        CgEmit(G, 'if ' + Expr(G, N.Left) + ' then' + #10);
        Branch(G, N.Right, N.ElseBody = NoNode);
        if N.ElseBody <> NoNode then
        begin
          EmitIndent(G);
          CgEmit(G, 'else' + #10);
          Branch(G, N.ElseBody, True);
        end;
      end;

    nkWhile:
      begin
        EmitIndent(G);
        CgEmit(G, 'while ' + Expr(G, N.Left) + ' do' + #10);
        Stmt(G, N.Right);
      end;

    nkCallStmt:
      begin
        EmitIndent(G);
        CgEmit(G, NodeName(G, N.Left) + ArgsText(G, N.Right) + ';' + #10);
      end;

    nkFor:
      begin
        EmitIndent(G);
        CgEmit(G, 'for ' + Expr(G, N.Left) + ' := ' + Expr(G, N.FromNode));
        if N.Value = 1 then
          CgEmit(G, ' downto ')
        else
          CgEmit(G, ' to ');
        CgEmit(G, Expr(G, N.ToNode) + ' do' + #10);
        Branch(G, N.Right, True);
      end;

    nkCase:
      begin
        EmitIndent(G);
        CgEmit(G, 'case ' + Expr(G, N.Left) + ' of' + #10);
        Inc(G.Indent);
        BranchId := N.Right;
        while BranchId <> NoNode do
        begin
          Br := AstNode(G.Ast^, BranchId);
          EmitIndent(G);
          { Сталі гілки — ланцюжок через Next; друкуємо через кому. }
          ConstId := Br.Left;
          Consts := '';
          while ConstId <> NoNode do
          begin
            if Consts <> '' then
              Consts := Consts + ', ';
            Consts := Consts + Expr(G, ConstId);
            ConstId := AstNode(G.Ast^, ConstId).Next;
          end;
          CgEmit(G, Consts + ':' + #10);
          Inc(G.Indent);
          Stmt(G, Br.Right);
          Dec(G.Indent);
          BranchId := Br.Next;
        end;
        if N.ElseBody <> NoNode then
        begin
          EmitIndent(G);
          CgEmit(G, 'else' + #10);
          Inc(G.Indent);
          { ElseBody у case — ЛАНЦЮЖОК операторів, а не один. Читати
            лише перший означало тихо викинути решту з програми. }
          StmtChain(G, N.ElseBody);
          Dec(G.Indent);
        end;
        Dec(G.Indent);
        EmitIndent(G);
        CgEmit(G, 'end;' + #10);
      end;

    nkRepeat:
      begin
        EmitIndent(G);
        CgEmit(G, 'repeat' + #10);
        Inc(G.Indent);
        StmtChain(G, N.Left);
        Dec(G.Indent);
        EmitIndent(G);
        CgEmit(G, 'until ' + Expr(G, N.Right) + ';' + #10);
      end;
  else
    begin
      Inc(G.Unsupported);
      EmitIndent(G);
      CgEmit(G, '{ не підтримано: ' + #10 + '}' + #10);
    end;
  end;
end;

procedure Decl(var G: TCodeGen; Id: TNodeId);
var
  N, NameNode: TNode;
  ChainId: TNodeId;
  NameId: TNodeId;
  Names: string;
begin
  if (G.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(G.Ast^, Id);
  { Оголошення з ПІДКЛЮЧЕНОГО ЮНІТА не друкуємо: програма бере їх
    через «uses», а не переписує собі. }
  if N.Foreign then
    Exit;
  case N.Kind of
    nkVarDecl:
      begin
        { Pascal не дозволяє «var x: LongInt; var y: LongInt» поспіль —
          заголовок секції друкуємо лише коли він змінюється. }
        if G.LastSection <> 'v' then
        begin
          CgEmit(G, 'var' + #10);
          G.LastSection := 'v';
        end;
        Names := '';
        NameId := N.Left;
        while NameId <> NoNode do
        begin
          NameNode := AstNode(G.Ast^, NameId);
          if Names <> '' then
            Names := Names + ', ';
          Names := Names + NodeName(G, NameId);
          NameId := NameNode.Next;
        end;
        EmitIndent(G);
        { Ініціалізатор «name: Type = вираз» — у FromNode. }
        if N.FromNode <> NoNode then
          CgEmit(G, Names + ': ' + TypeText(G, N.Right) + ' = ' +
            Expr(G, N.FromNode) + ';' + #10)
        else
          CgEmit(G, Names + ': ' + TypeText(G, N.Right) + ';' + #10);
      end;
    nkConstDecl:
      begin
        { Стала мусить потрапити у вивід. Раніше nkConstDecl падав у
          else гілки Decl, і програма виходила без неї: FPC казав
          «Identifier not found», а користувач шукав помилку в себе. }
        if G.LastSection <> 'c' then
        begin
          CgEmit(G, 'const' + #10);
          G.LastSection := 'c';
        end;
        EmitIndent(G);
        CgEmit(G, NodeName(G, N.Left) + ' = ' + Expr(G, N.Right) + ';' + #10);
      end;

    nkTypeDecl:
      begin
        if G.LastSection <> 't' then
        begin
          CgEmit(G, 'type' + #10);
          G.LastSection := 't';
        end;
        EmitIndent(G);
        CgEmit(G, NodeName(G, N.Left) + ' = ' + TypeText(G, N.Right) + ';' + #10);
      end;

    nkRoutineDecl:
      begin
        EmitIndent(G);
        if N.Value = 1 then
          CgEmit(G, 'function ' + NodeName(G, N.Left) + ParamsText(G, N.Params) +
            ': ' + TypeText(G, N.Right) + ';' + #10)
        else
          CgEmit(G, 'procedure ' + NodeName(G, N.Left) + ParamsText(G, N.Params) +
            ';' + #10);
        { Локальні var мусять бути в сигнатурі, а не в тілі: Pascal
          не дозволяє оголошувати змінні серед операторів. }
        { Секцію скидаємо: інакше заголовок «var» не надрукується, бо
          він уже був надрукований для глобальних змінних. }
        G.LastSection := #0;
        ChainId := AstNode(G.Ast^, N.Left).Next;
        while ChainId <> NoNode do
        begin
          if AstNode(G.Ast^, ChainId).Kind = nkVarDecl then
            Decl(G, ChainId);
          ChainId := AstNode(G.Ast^, ChainId).Next;
        end;
        { оголошення й тіло — у ланцюжку під вузлом імені }
        StmtChain(G, AstNode(G.Ast^, N.Left).Next);
      end;
  else
    begin
      Inc(G.Unsupported);
    end;
  end;
end;

procedure CgSetOwnLimit(var G: TCodeGen; Limit: LongInt);
begin
  G.OwnLimit := Limit;
end;

{ Рядок «uses A, B;» у вивід. Без нього текст програми не
  компілюється окремо: FPC не знає ні сталих, ні сигнатур із юнітів. }
procedure EmitUsesClause(var G: TCodeGen);
var
  Id: TNodeId;
  N: TNode;
  Name, Line: string;
  I: LongInt;
begin
  if (G.Ast = nil) or (G.Ast^.UsesList = NoNode) then
    Exit;
  Line := 'uses ';
  Id := G.Ast^.UsesList;
  while Id <> NoNode do
  begin
    N := AstNode(G.Ast^, Id);
    Name := '';
    for I := 0 to N.NameLen - 1 do
      Name := Name + G.Source[N.NameOff + I];
    if Line <> 'uses ' then
      Line := Line + ', ';
    Line := Line + Name;
    Id := N.Next;
  end;
  Line := Line + ';';
  CgEmit(G, Line + #10);
  CgEmit(G, #10);
end;

function CgGenerate(var G: TCodeGen): Boolean;
var
  Id: TNodeId;
  N: TNode;
  Body: TNodeId;
begin
  Result := False;
  Body := NoNode;
  if (G.Ast = nil) or (G.Ast^.Root = NoNode) then
    Exit;
  EmitUsesClause(G);
  Id := G.Ast^.Root;
  while Id <> NoNode do
  begin
    N := AstNode(G.Ast^, Id);
    if N.Kind <> nkCompound then
      Decl(G, Id)
    else
      Body := Id;
    Id := N.Next;
  end;

  { Тіло програми — окремо й останнім: воно не оголошення, і без нього
    вивід містив би лише «x: LongInt;» без жодного оператора. }
  if Body <> NoNode then
  begin
    EmitIndent(G);
    CgEmit(G, 'begin' + #10);
    Inc(G.Indent);
    StmtChain(G, AstNode(G.Ast^, Body).Left);
    Dec(G.Indent);
    EmitIndent(G);
    CgEmit(G, 'end.' + #10);
  end;

  Result := not G.Buf.Overflow;
end;

function CgUnsupportedCount(const G: TCodeGen): LongInt;
begin
  Result := G.Unsupported;
end;

end.
