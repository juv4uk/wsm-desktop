{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перший генератор коду Кісточки: з дерева програми одразу виконуваний ELF64
  для Linux x86-64. Без асемблера, лінкера, RTL і libc.

  Приймає: program, var типу LongInt, begin..end, присвоєння, if, while,
  Halt; вирази з + - * div mod, унарним мінусом і порівняннями.
  Усе інше відхиляється: краще відмова, ніж тихо неправильна програма.

  Арифметика як у FPC на 64-бітній цілі: обчислення в 64 бітах, у змінну
  LongInt потрапляють молодші 32. Ділення на нуль завершує з кодом 200.
}
{$mode objfpc}{$H-}{$J-}
unit kistochka_codegen;

interface

uses
  kistochka_ast;

const
  KISTOCHKA_MAX_IMAGE = 262144;
  KISTOCHKA_MAX_VARIABLES = 512;

type
  TCodeError = (
    ceNone,
    ceNotProgram,
    ceUnsupported,
    ceUnknownName,
    ceDuplicateName,
    ceTypeMismatch,
    ceNumberRange,
    ceTooLarge
  );

  TImage = array[0..KISTOCHKA_MAX_IMAGE - 1] of Byte;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset: LongInt): Boolean;

implementation

uses
  kistochka_lexer;

const
  HeaderSize = 120;
  LoadAddress = QWord($400000);

type
  TValueType = (vtInteger, vtBoolean);

  TVariable = record
    Offset: LongInt;
    Length: LongInt;
  end;

var
  Text: PChar;
  TextLength: LongInt;
  Tree: PAstArena;
  Buffer: ^TImage;
  Size: LongInt;
  Failure: TCodeError;
  FailureOffset: LongInt;
  Variables: array[0..KISTOCHKA_MAX_VARIABLES - 1] of TVariable;
  VariableCount: LongInt;

procedure Fail(Code: TCodeError; Node: TAstNodeId);
begin
  if Failure <> ceNone then
    Exit;
  Failure := Code;
  if Node >= 0 then
    FailureOffset := Tree^.Nodes[Node].StartOffset
  else
    FailureOffset := 0;
end;

procedure Emit(Value: Byte);
begin
  if Size >= KISTOCHKA_MAX_IMAGE then
  begin
    Fail(ceTooLarge, -1);
    Exit;
  end;
  Buffer^[Size] := Value;
  Inc(Size);
end;

procedure Emit2(A, B: Byte);
begin
  Emit(A);
  Emit(B);
end;

procedure Emit3(A, B, C: Byte);
begin
  Emit(A);
  Emit(B);
  Emit(C);
end;

procedure EmitNumber(Value: QWord; Bytes: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Bytes - 1 do
    Emit(Byte((Value shr (8 * I)) and $FF));
end;

procedure Patch(Position: LongInt; Value: LongInt);
var
  I: LongInt;
  Bits: LongWord;
begin
  if Failure <> ceNone then
    Exit;
  Bits := LongWord(Value);
  for I := 0 to 3 do
    Buffer^[Position + I] := Byte((Bits shr (8 * I)) and $FF);
end;

{ Перехід уперед: повертає місце, куди потім записати відстань. }
function JumpForward(Conditional: Boolean): LongInt;
begin
  if Conditional then
  begin
    Emit3($48, $85, $C0);        { test rax, rax }
    Emit2($0F, $84);             { jz }
  end
  else
    Emit($E9);                   { jmp }
  Result := Size;
  EmitNumber(0, 4);
end;

procedure Land(Position: LongInt);
begin
  Patch(Position, Size - (Position + 4));
end;

procedure EmitExit;
begin
  Emit3($48, $89, $C7);          { mov rdi, rax }
  Emit($B8);                     { mov eax, 231 (exit_group) }
  EmitNumber(231, 4);
  Emit2($0F, $05);               { syscall }
end;

function LowerChar(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    LowerChar := Chr(Ord(C) + 32)
  else
    LowerChar := C;
end;

function SameName(FirstOffset, FirstLength, SecondOffset,
  SecondLength: LongInt): Boolean;
var
  I: LongInt;
begin
  SameName := False;
  if FirstLength <> SecondLength then
    Exit;
  for I := 0 to FirstLength - 1 do
    if LowerChar(Text[FirstOffset + I]) <> LowerChar(Text[SecondOffset + I]) then
      Exit;
  SameName := True;
end;

function NodeLength(Node: TAstNodeId): LongInt;
begin
  NodeLength := Tree^.Nodes[Node].EndOffset - Tree^.Nodes[Node].StartOffset;
end;

function IsWord(Node: TAstNodeId; Word: PChar): Boolean;
var
  I, Start: LongInt;
begin
  IsWord := False;
  Start := Tree^.Nodes[Node].StartOffset;
  for I := 0 to NodeLength(Node) - 1 do
    if (Word[I] = #0) or (LowerChar(Text[Start + I]) <> Word[I]) then
      Exit;
  IsWord := Word[NodeLength(Node)] = #0;
end;

{ Дужки розширюють межі вузла: для (B) ім'я — лише B. }
procedure NameSpan(Node: TAstNodeId; out Offset, Length: LongInt);
var
  Lexer: TLexer;
  Token: TToken;
  Start: LongInt;
begin
  Start := Tree^.Nodes[Node].StartOffset;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  repeat
    Token := LexerNext(Lexer);
  until Token.Kind <> tkLParen;
  Offset := Start + Token.Offset;
  Length := Token.Length;
end;

function FindVariable(Node: TAstNodeId): LongInt;
var
  I, Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  for I := 0 to VariableCount - 1 do
    if SameName(Variables[I].Offset, Variables[I].Length, Offset, Length) then
      Exit(I);
  FindVariable := -1;
end;

{ Зміщення змінної відносно rbp. }
function Slot(Index: LongInt): LongInt;
begin
  Slot := -4 * (Index + 1);
end;

{ Перша лексема після вузла. Дерево не зберігає селектори лівої частини,
  тому перевіряємо текст: інакше A[1] := 2 тихо стало б A := 2. }
function TokenAfter(Node: TAstNodeId): TTokenKind;
var
  Lexer: TLexer;
  Token: TToken;
  Start: LongInt;
begin
  Start := Tree^.Nodes[Node].EndOffset;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  Token := LexerNext(Lexer);
  TokenAfter := Token.Kind;
end;

function HasUsesClause: Boolean;
var
  Lexer: TLexer;
  Token: TToken;
begin
  HasUsesClause := False;
  LexerInit(Lexer, Text, TextLength);
  repeat
    Token := LexerNext(Lexer);
    if Token.Kind = tkUses then
      Exit(True);
  until (Token.Kind = tkEof) or (Token.Kind = tkInvalid);
end;

function Expression(Node: TAstNodeId): TValueType; forward;

procedure Require(Node: TAstNodeId; Wanted: TValueType);
var
  Got: TValueType;
begin
  Got := Expression(Node);
  if Got <> Wanted then
    Fail(ceTypeMismatch, Node);
end;

procedure Binary(Node: TAstNodeId; Operation: LongInt);
var
  Left, Right: TAstNodeId;
  SkipTrap: LongInt;
  Condition: Byte;
begin
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;
  Require(Left, vtInteger);
  Emit($50);                     { push rax }
  Require(Right, vtInteger);
  Emit3($48, $89, $C1);          { mov rcx, rax }
  Emit($58);                     { pop rax }

  if Operation = Ord(tkPlus) then
    Emit3($48, $01, $C8)
  else if Operation = Ord(tkMinus) then
    Emit3($48, $29, $C8)
  else if Operation = Ord(tkStar) then
  begin
    Emit3($48, $0F, $AF);
    Emit($C1);
  end
  else if (Operation = Ord(tkDiv)) or (Operation = Ord(tkMod)) then
  begin
    Emit3($48, $85, $C9);        { test rcx, rcx }
    Emit2($0F, $85);             { jnz }
    SkipTrap := Size;
    EmitNumber(0, 4);
    Emit($B8);                   { mov eax, 200 }
    EmitNumber(200, 4);
    EmitExit;
    Land(SkipTrap);
    Emit2($48, $99);             { cqo }
    Emit3($48, $F7, $F9);        { idiv rcx }
    if Operation = Ord(tkMod) then
      Emit3($48, $89, $D0);      { mov rax, rdx }
  end
  else
  begin
    if Operation = Ord(tkEqual) then Condition := $94
    else if Operation = Ord(tkNotEqual) then Condition := $95
    else if Operation = Ord(tkLess) then Condition := $9C
    else if Operation = Ord(tkLessEqual) then Condition := $9E
    else if Operation = Ord(tkGreater) then Condition := $9F
    else if Operation = Ord(tkGreaterEqual) then Condition := $9D
    else
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);        { cmp rax, rcx }
    Emit3($0F, Condition, $C0);  { setcc al }
    Emit3($0F, $B6, $C0);        { movzx eax, al }
  end;
end;

{ Значення лишається в rax. }
function Expression(Node: TAstNodeId): TValueType;
var
  Kind: TAstNodeKind;
  Operation, Index: LongInt;
begin
  Expression := vtInteger;
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  Kind := Tree^.Nodes[Node].Kind;
  Operation := Tree^.Nodes[Node].OperatorCode;

  case Kind of
    { Значення виразу — останній нащадок обгортки. }
    akExpression:
      Expression := Expression(Tree^.Nodes[Node].LastChild);

    akIntegerLiteral:
      begin
        if Tree^.Nodes[Node].Value > QWord(High(LongInt)) then
          Fail(ceNumberRange, Node);
        Emit2($48, $B8);         { mov rax, imm64 }
        EmitNumber(Tree^.Nodes[Node].Value, 8);
      end;

    akIdentifier:
      begin
        Index := FindVariable(Node);
        if Index < 0 then
          Fail(ceUnknownName, Node)
        else
        begin
          Emit3($48, $63, $85);  { movsxd rax, dword [rbp+d32] }
          EmitNumber(LongWord(Slot(Index)), 4);
        end;
      end;

    akUnaryExpression:
      begin
        Require(Tree^.Nodes[Node].FirstChild, vtInteger);
        if Operation = Ord(tkMinus) then
          Emit3($48, $F7, $D8)   { neg rax }
        else if Operation <> Ord(tkPlus) then
          Fail(ceUnsupported, Node);
      end;

    akBinaryExpression:
      begin
        Binary(Node, Operation);
        if (Operation = Ord(tkEqual)) or (Operation = Ord(tkNotEqual)) or
           (Operation = Ord(tkLess)) or (Operation = Ord(tkLessEqual)) or
           (Operation = Ord(tkGreater)) or
           (Operation = Ord(tkGreaterEqual)) then
          Expression := vtBoolean;
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

procedure Statement(Node: TAstNodeId); forward;

procedure Call(Node: TAstNodeId);
var
  Callee, Argument: TAstNodeId;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  if (Callee < 0) or not IsWord(Callee, 'halt') then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if Argument < 0 then
  begin
    Emit2($31, $C0);             { xor eax, eax }
    EmitExit;
    Exit;
  end;
  if Tree^.Nodes[Argument].NextSibling >= 0 then
    Fail(ceUnsupported, Node);
  Require(Argument, vtInteger);
  EmitExit;
end;

procedure Statement(Node: TAstNodeId);
var
  First, Second, Third, Child: TAstNodeId;
  Index, SkipThen, SkipElse, Start: LongInt;
begin
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  First := Tree^.Nodes[Node].FirstChild;

  case Tree^.Nodes[Node].Kind of
    akCompoundStatement:
      begin
        Child := First;
        while Child >= 0 do
        begin
          Statement(Child);
          Child := Tree^.Nodes[Child].NextSibling;
        end;
      end;

    akEmptyStatement: ;

    akAssignment:
      begin
        Index := FindVariable(First);
        if Index < 0 then
          Fail(ceUnknownName, First)
        else if TokenAfter(First) <> tkAssign then
          Fail(ceUnsupported, Node)
        else
        begin
          Require(Tree^.Nodes[Node].LastChild, vtInteger);
          Emit2($89, $85);       { mov dword [rbp+d32], eax }
          EmitNumber(LongWord(Slot(Index)), 4);
        end;
      end;

    akCallExpression:
      Call(Node);

    akIfStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        if Second < 0 then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        Third := Tree^.Nodes[Second].NextSibling;
        Require(First, vtBoolean);
        SkipThen := JumpForward(True);
        Statement(Second);
        if Third < 0 then
          Land(SkipThen)
        else
        begin
          SkipElse := JumpForward(False);
          Land(SkipThen);
          Statement(Third);
          Land(SkipElse);
        end;
      end;

    akWhileStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        Start := Size;
        Require(First, vtBoolean);
        SkipThen := JumpForward(True);
        Statement(Second);
        Emit($E9);
        EmitNumber(LongWord(Start - (Size + 4)), 4);
        Land(SkipThen);
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

procedure DeclareVariables(Section: TAstNodeId);
var
  Declaration, Child, TypeNode: TAstNodeId;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if (TypeNode < 0) or (Tree^.Nodes[TypeNode].Kind <> akNamedType) or
       not IsWord(TypeNode, 'longint') then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    Child := Tree^.Nodes[Declaration].FirstChild;
    while (Child >= 0) and (Child <> TypeNode) do
    begin
      if Tree^.Nodes[Child].Kind <> akIdentifier then
        Fail(ceUnsupported, Child)
      else if (FindVariable(Child) >= 0) or IsWord(Child, 'halt') then
        Fail(ceDuplicateName, Child)
      else if VariableCount >= KISTOCHKA_MAX_VARIABLES then
        Fail(ceTooLarge, Child)
      else
      begin
        Variables[VariableCount].Offset := Tree^.Nodes[Child].StartOffset;
        Variables[VariableCount].Length := NodeLength(Child);
        Inc(VariableCount);
      end;
      Child := Tree^.Nodes[Child].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

procedure WriteHeader;
var
  Total: LongInt;
begin
  Total := Size;
  Size := 0;
  Emit($7F); Emit(Ord('E')); Emit(Ord('L')); Emit(Ord('F'));
  Emit3(2, 1, 1);                { 64 біти, little-endian, версія 1 }
  EmitNumber(0, 8);
  Emit(0);
  EmitNumber(2, 2);              { виконуваний }
  EmitNumber(62, 2);             { x86-64 }
  EmitNumber(1, 4);
  EmitNumber(LoadAddress + HeaderSize, 8);
  EmitNumber(64, 8);             { таблиця сегментів }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(64, 2);
  EmitNumber(56, 2);
  EmitNumber(1, 2);
  EmitNumber(0, 6);
  EmitNumber(1, 4);              { PT_LOAD }
  EmitNumber(5, 4);              { читати й виконувати }
  EmitNumber(0, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber($1000, 8);
  Size := Total;
end;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset: LongInt): Boolean;
var
  Child, Body: TAstNodeId;
  I, Frame: LongInt;
begin
  Text := Source;
  TextLength := SourceLength;
  Tree := @Arena;
  Buffer := @Image;
  Size := HeaderSize;
  Failure := ceNone;
  FailureOffset := 0;
  VariableCount := 0;
  Body := -1;

  if (Root < 0) or (Arena.Nodes[Root].Kind <> akProgram) then
    Fail(ceNotProgram, Root)
  else if HasUsesClause then
    Fail(ceUnsupported, Root)
  else
  begin
    Child := Arena.Nodes[Root].FirstChild;
    while (Child >= 0) and (Failure = ceNone) do
    begin
      case Arena.Nodes[Child].Kind of
        akIdentifier: ;          { назва програми }
        akVarSection: DeclareVariables(Child);
        akCompoundStatement: Body := Child;
      else
        Fail(ceUnsupported, Child);
      end;
      Child := Arena.Nodes[Child].NextSibling;
    end;
  end;

  if (Failure = ceNone) and (Body < 0) then
    Fail(ceUnsupported, Root);

  if Failure = ceNone then
  begin
    Frame := 16 * ((4 * VariableCount + 15) div 16);
    Emit3($48, $89, $E5);        { mov rbp, rsp }
    Emit3($48, $81, $EC);        { sub rsp, imm32 }
    EmitNumber(LongWord(Frame), 4);
    for I := 0 to VariableCount - 1 do
    begin
      Emit2($C7, $85);           { mov dword [rbp+d32], 0 }
      EmitNumber(LongWord(Slot(I)), 4);
      EmitNumber(0, 4);
    end;
    Statement(Body);
    Emit2($31, $C0);
    EmitExit;
  end;

  if Failure = ceNone then
    WriteHeader;

  Error := Failure;
  ErrorOffset := FailureOffset;
  if Failure = ceNone then
    ImageLength := Size
  else
    ImageLength := 0;
  GenerateElf := Failure = ceNone;
end;

end.
