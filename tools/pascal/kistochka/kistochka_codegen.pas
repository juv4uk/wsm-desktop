{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перший генератор коду Кісточки: з дерева програми одразу виконуваний ELF64
  для Linux x86-64. Без асемблера, лінкера, RTL і libc.

  Приймає: program, var типу LongInt, begin..end, присвоєння, if, while,
  Halt; вирази з + - * div mod, унарним мінусом і порівняннями; процедури й
  функції LongInt з параметрами (за значенням, const, var), локальними
  змінними, Result, Exit і рекурсією.

  Виклик свій: аргументи кладуться в стек зліва направо, rbp — рамка
  підпрограми, r15 — глобальні змінні, результат функції в rax.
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
  KISTOCHKA_MAX_ROUTINES = 256;
  KISTOCHKA_MAX_LOCALS = 256;
  KISTOCHKA_MAX_PARAMETERS = 16;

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

  { Де лежить значення: глобальне [r15], рамка [rbp] або адреса в рамці. }
  TPlace = (plGlobal, plFrame, plReference);

  TLocal = record
    Offset: LongInt;
    Length: LongInt;
    Place: TPlace;
    Displacement: LongInt;
    ReadOnly: Boolean;
  end;

  TRoutine = record
    Offset: LongInt;
    Length: LongInt;
    Position: LongInt;
    IsFunction: Boolean;
    ParameterCount: LongInt;
    ByReference: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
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
  Routines: array[0..KISTOCHKA_MAX_ROUTINES - 1] of TRoutine;
  RoutineCount: LongInt;
  Locals: array[0..KISTOCHKA_MAX_LOCALS - 1] of TLocal;
  LocalCount: LongInt;
  { -1 — головна програма. }
  Current: LongInt;
  ResultSlot: LongInt;
  ProgramName: TAstNodeId;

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

function NameIs(Node: TAstNodeId; Word: PChar): Boolean;
var
  I, Offset, Length: LongInt;
begin
  NameIs := False;
  NameSpan(Node, Offset, Length);
  for I := 0 to Length - 1 do
    if (Word[I] = #0) or (LowerChar(Text[Offset + I]) <> Word[I]) then
      Exit;
  NameIs := Word[Length] = #0;
end;

function FindGlobal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to VariableCount - 1 do
    if SameName(Variables[I].Offset, Variables[I].Length, Offset, Length) then
      Exit(I);
  FindGlobal := -1;
end;

function FindLocal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to LocalCount - 1 do
    if SameName(Locals[I].Offset, Locals[I].Length, Offset, Length) then
      Exit(I);
  FindLocal := -1;
end;

function FindRoutine(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to RoutineCount - 1 do
    if SameName(Routines[I].Offset, Routines[I].Length, Offset, Length) then
      Exit(I);
  FindRoutine := -1;
end;

function InFunction: Boolean;
begin
  InFunction := (Current >= 0) and Routines[Current].IsFunction;
end;

{ Ім'я як змінна в поточній області: локальна, Result, потім глобальна. }
function FindPlace(Node: TAstNodeId; out Place: TPlace;
  out Displacement: LongInt; out ReadOnly: Boolean): Boolean;
var
  Index, Offset, Length: LongInt;
begin
  Place := plGlobal;
  Displacement := 0;
  ReadOnly := False;
  NameSpan(Node, Offset, Length);
  Index := FindLocal(Offset, Length);
  if Index >= 0 then
  begin
    Place := Locals[Index].Place;
    Displacement := Locals[Index].Displacement;
    ReadOnly := Locals[Index].ReadOnly;
    Exit(True);
  end;
  if InFunction and NameIs(Node, 'result') then
  begin
    Place := plFrame;
    Displacement := ResultSlot;
    Exit(True);
  end;
  Index := FindGlobal(Offset, Length);
  if Index < 0 then
    Exit(False);
  Displacement := -4 * (Index + 1);
  FindPlace := True;
end;

procedure EmitLoad(Place: TPlace; Displacement: LongInt);
begin
  case Place of
    plGlobal: Emit3($49, $63, $87);      { movsxd rax, dword [r15+d32] }
    plFrame: Emit3($48, $63, $85);       { movsxd rax, dword [rbp+d32] }
    plReference: Emit3($48, $8B, $8D);   { mov rcx, [rbp+d32] }
  end;
  EmitNumber(LongWord(Displacement), 4);
  if Place = plReference then
    Emit3($48, $63, $01);                { movsxd rax, dword [rcx] }
end;

procedure EmitStore(Place: TPlace; Displacement: LongInt);
begin
  case Place of
    plGlobal: Emit3($41, $89, $87);      { mov [r15+d32], eax }
    plFrame: Emit2($89, $85);            { mov [rbp+d32], eax }
    plReference: Emit3($48, $8B, $8D);
  end;
  EmitNumber(LongWord(Displacement), 4);
  if Place = plReference then
    Emit2($89, $01);                     { mov [rcx], eax }
end;

procedure EmitAddress(Place: TPlace; Displacement: LongInt);
begin
  case Place of
    plGlobal: Emit3($49, $8D, $87);      { lea rax, [r15+d32] }
    plFrame: Emit3($48, $8D, $85);       { lea rax, [rbp+d32] }
    plReference: Emit3($48, $8B, $85);   { mov rax, [rbp+d32] }
  end;
  EmitNumber(LongWord(Displacement), 4);
end;

procedure EmitReturn;
begin
  if InFunction then
    EmitLoad(plFrame, ResultSlot);
  Emit3($48, $89, $EC);                  { mov rsp, rbp }
  Emit2($5D, $C3);                       { pop rbp; ret }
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
procedure Require(Node: TAstNodeId; Wanted: TValueType); forward;

{ Аргумент var — лише сама змінна, без дужок і обчислень. }
procedure ReferenceArgument(Node: TAstNodeId);
var
  Place: TPlace;
  Displacement: LongInt;
  ReadOnly: Boolean;
begin
  while Tree^.Nodes[Node].Kind = akExpression do
    Node := Tree^.Nodes[Node].LastChild;
  if (Tree^.Nodes[Node].Kind <> akIdentifier) or
     (Text[Tree^.Nodes[Node].StartOffset] = '(') then
    Fail(ceTypeMismatch, Node)
  else if not FindPlace(Node, Place, Displacement, ReadOnly) then
    Fail(ceUnknownName, Node)
  else if ReadOnly then
    Fail(ceTypeMismatch, Node)
  else
    EmitAddress(Place, Displacement);
end;

procedure Invoke(Routine: LongInt; Argument, Node: TAstNodeId);
var
  Count: LongInt;
begin
  Count := 0;
  while (Argument >= 0) and (Failure = ceNone) do
  begin
    if Count >= Routines[Routine].ParameterCount then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if Routines[Routine].ByReference[Count] then
      ReferenceArgument(Argument)
    else
      Require(Argument, vtInteger);
    Emit($50);                           { push rax }
    Inc(Count);
    Argument := Tree^.Nodes[Argument].NextSibling;
  end;
  if Count <> Routines[Routine].ParameterCount then
    Fail(ceTypeMismatch, Node);
  Emit($E8);                             { call rel32 }
  EmitNumber(LongWord(Routines[Routine].Position - (Size + 4)), 4);
  if Count > 0 then
  begin
    Emit3($48, $81, $C4);                { add rsp, imm32 }
    EmitNumber(8 * Count, 4);
  end;
end;

{ Підпрограма за іменем; локальна чи глобальна змінна її затуляє. }
function CalledRoutine(Name: TAstNodeId): LongInt;
var
  Offset, Length: LongInt;
begin
  CalledRoutine := -1;
  NameSpan(Name, Offset, Length);
  if (FindLocal(Offset, Length) < 0) and (FindGlobal(Offset, Length) < 0) then
    CalledRoutine := FindRoutine(Offset, Length);
end;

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
  Operation, Routine, Displacement: LongInt;
  Place: TPlace;
  ReadOnly: Boolean;
  Callee: TAstNodeId;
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
      if FindPlace(Node, Place, Displacement, ReadOnly) then
        EmitLoad(Place, Displacement)
      else
      begin
        { Функція без аргументів викликається самим іменем. }
        Routine := CalledRoutine(Node);
        if Routine < 0 then
          Fail(ceUnknownName, Node)
        else if not Routines[Routine].IsFunction then
          Fail(ceTypeMismatch, Node)
        else
          Invoke(Routine, -1, Node);
      end;

    akCallExpression:
      begin
        Callee := Tree^.Nodes[Node].FirstChild;
        Routine := CalledRoutine(Callee);
        if Routine < 0 then
          Fail(ceUnknownName, Node)
        else if not Routines[Routine].IsFunction then
          Fail(ceTypeMismatch, Node)
        else
          Invoke(Routine, Tree^.Nodes[Callee].NextSibling, Node);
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
  Routine: LongInt;
  After: TTokenKind;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  if Callee < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  { Селектори на кшталт P.X дерево не зберігає — не приймаємо їх мовчки. }
  After := TokenAfter(Callee);
  if (After <> tkLParen) and (After <> tkSemicolon) and (After <> tkEnd) and
     (After <> tkElse) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Argument := Tree^.Nodes[Callee].NextSibling;

  if NameIs(Callee, 'halt') then
  begin
    if Argument < 0 then
      Emit2($31, $C0)            { xor eax, eax }
    else
    begin
      if Tree^.Nodes[Argument].NextSibling >= 0 then
        Fail(ceUnsupported, Node);
      Require(Argument, vtInteger);
    end;
    EmitExit;
  end
  else if NameIs(Callee, 'exit') then
  begin
    if Argument >= 0 then
    begin
      if (not InFunction) or (Tree^.Nodes[Argument].NextSibling >= 0) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Require(Argument, vtInteger);
      EmitStore(plFrame, ResultSlot);
    end;
    if Current >= 0 then
      EmitReturn
    else
    begin
      Emit2($31, $C0);
      EmitExit;
    end;
  end
  else
  begin
    Routine := CalledRoutine(Callee);
    if Routine < 0 then
      Fail(ceUnknownName, Node)
    else
      Invoke(Routine, Argument, Node);
  end;
end;

procedure Statement(Node: TAstNodeId);
var
  First, Second, Third, Child: TAstNodeId;
  SkipThen, SkipElse, Start, Displacement, Offset, Length: LongInt;
  Place: TPlace;
  ReadOnly: Boolean;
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
        if not FindPlace(First, Place, Displacement, ReadOnly) then
        begin
          { Ім'я самої функції ліворуч — це її результат. }
          NameSpan(First, Offset, Length);
          if InFunction and SameName(Routines[Current].Offset,
            Routines[Current].Length, Offset, Length) then
          begin
            Place := plFrame;
            Displacement := ResultSlot;
          end
          else
          begin
            Fail(ceUnknownName, First);
            Exit;
          end;
        end;
        if ReadOnly then
          Fail(ceTypeMismatch, First)
        else if TokenAfter(First) <> tkAssign then
          Fail(ceUnsupported, Node)
        else
        begin
          Require(Tree^.Nodes[Node].LastChild, vtInteger);
          EmitStore(Place, Displacement);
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

{ Імена, які в підмножині не можна перевизначати. }
function Reserved(Node: TAstNodeId): Boolean;
begin
  Reserved := NameIs(Node, 'halt') or NameIs(Node, 'exit') or
    NameIs(Node, 'longint');
end;

function TakenGlobally(Node: TAstNodeId): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  TakenGlobally := Reserved(Node) or (FindGlobal(Offset, Length) >= 0) or
    (FindRoutine(Offset, Length) >= 0) or
    ((ProgramName >= 0) and SameName(Offset, Length,
      Tree^.Nodes[ProgramName].StartOffset, NodeLength(ProgramName)));
end;

procedure AddLocal(Node: TAstNodeId; Place: TPlace; Displacement: LongInt;
  ReadOnly: Boolean);
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  if Reserved(Node) or (FindLocal(Offset, Length) >= 0) or
     SameName(Routines[Current].Offset, Routines[Current].Length,
       Offset, Length) or
     (InFunction and NameIs(Node, 'result')) then
    Fail(ceDuplicateName, Node)
  else if LocalCount >= KISTOCHKA_MAX_LOCALS then
    Fail(ceTooLarge, Node)
  else
  begin
    Locals[LocalCount].Offset := Offset;
    Locals[LocalCount].Length := Length;
    Locals[LocalCount].Place := Place;
    Locals[LocalCount].Displacement := Displacement;
    Locals[LocalCount].ReadOnly := ReadOnly;
    Inc(LocalCount);
  end;
end;

function IsLongInt(Node: TAstNodeId): Boolean;
begin
  IsLongInt := (Node >= 0) and (Tree^.Nodes[Node].Kind = akNamedType) and
    IsWord(Node, 'longint');
end;

{ Секція var: глобальна в програмі, локальна в підпрограмі. }
procedure DeclareVariables(Section: TAstNodeId; var FrameSlots: LongInt);
var
  Declaration, Child, TypeNode: TAstNodeId;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if not IsLongInt(TypeNode) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    Child := Tree^.Nodes[Declaration].FirstChild;
    while (Child >= 0) and (Child <> TypeNode) do
    begin
      if Tree^.Nodes[Child].Kind <> akIdentifier then
        Fail(ceUnsupported, Child)
      else if Current >= 0 then
      begin
        Inc(FrameSlots);
        AddLocal(Child, plFrame, -4 * FrameSlots, False);
      end
      else if TakenGlobally(Child) then
        Fail(ceDuplicateName, Child)
      else if VariableCount >= KISTOCHKA_MAX_VARIABLES then
        Fail(ceTooLarge, Child)
      else
        NameSpan(Child, Variables[VariableCount].Offset,
          Variables[VariableCount].Length);
      if (Current < 0) and (Failure = ceNone) then
        Inc(VariableCount);
      Child := Tree^.Nodes[Child].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

procedure CompileRoutine(Node: TAstNodeId);
var
  Name, Child, Part, TypeNode, Body: TAstNodeId;
  I, Count, FrameSlots, Operation: LongInt;
begin
  if RoutineCount >= KISTOCHKA_MAX_ROUTINES then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Name := Tree^.Nodes[Node].FirstChild;
  if (Name < 0) or (Tree^.Nodes[Name].Kind <> akIdentifier) or
     (TokenAfter(Name) = tkDot) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if TakenGlobally(Name) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;

  Current := RoutineCount;
  NameSpan(Name, Routines[Current].Offset, Routines[Current].Length);
  Routines[Current].Position := Size;
  Routines[Current].IsFunction :=
    Tree^.Nodes[Node].OperatorCode = Ord(tkFunction);
  Routines[Current].ParameterCount := 0;
  Inc(RoutineCount);
  LocalCount := 0;
  FrameSlots := 0;
  Body := -1;

  { Спершу порахувати параметри: від їх кількості залежать зміщення. }
  Child := Tree^.Nodes[Name].NextSibling;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
  begin
    Operation := Tree^.Nodes[Child].OperatorCode;
    TypeNode := Tree^.Nodes[Child].LastChild;
    if (not IsLongInt(TypeNode)) or
       ((Operation <> Ord(tkIdentifier)) and (Operation <> Ord(tkConst)) and
        (Operation <> Ord(tkVar))) then
      Fail(ceUnsupported, Child);
    Part := Tree^.Nodes[Child].FirstChild;
    while (Part >= 0) and (Part <> TypeNode) do
    begin
      Count := Routines[Current].ParameterCount;
      if Count >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Part);
        Exit;
      end;
      Routines[Current].ByReference[Count] := Operation = Ord(tkVar);
      Inc(Routines[Current].ParameterCount);
      Part := Tree^.Nodes[Part].NextSibling;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;

  if Routines[Current].IsFunction then
  begin
    if not IsLongInt(Child) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
    FrameSlots := 1;
    ResultSlot := -4;
  end;

  { Останній аргумент лежить найближче: [rbp+16]. }
  Count := 0;
  Part := Tree^.Nodes[Name].NextSibling;
  while (Part >= 0) and (Tree^.Nodes[Part].Kind = akParameter) do
  begin
    Operation := Tree^.Nodes[Part].OperatorCode;
    TypeNode := Tree^.Nodes[Part].LastChild;
    Body := Tree^.Nodes[Part].FirstChild;
    while (Body >= 0) and (Body <> TypeNode) and (Failure = ceNone) do
    begin
      I := 16 + 8 * (Routines[Current].ParameterCount - 1 - Count);
      if Operation = Ord(tkVar) then
        AddLocal(Body, plReference, I, False)
      else
        AddLocal(Body, plFrame, I, Operation = Ord(tkConst));
      Inc(Count);
      Body := Tree^.Nodes[Body].NextSibling;
    end;
    Part := Tree^.Nodes[Part].NextSibling;
  end;
  Body := -1;

  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akVarSection: DeclareVariables(Child, FrameSlots);
      akCompoundStatement: Body := Child;
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if Body < 0 then
    Fail(ceUnsupported, Node);
  if Failure <> ceNone then
    Exit;

  Emit($55);                             { push rbp }
  Emit3($48, $89, $E5);                  { mov rbp, rsp }
  Emit3($48, $81, $EC);                  { sub rsp, imm32 }
  EmitNumber(16 * ((4 * FrameSlots + 15) div 16), 4);
  for I := 1 to FrameSlots do
  begin
    Emit2($C7, $85);                     { mov dword [rbp+d32], 0 }
    EmitNumber(LongWord(-4 * I), 4);
    EmitNumber(0, 4);
  end;
  Statement(Body);
  EmitReturn;
  Current := -1;
  LocalCount := 0;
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
  I, Unused, ToMain: LongInt;
begin
  Text := Source;
  TextLength := SourceLength;
  Tree := @Arena;
  Buffer := @Image;
  Size := HeaderSize;
  Failure := ceNone;
  FailureOffset := 0;
  VariableCount := 0;
  RoutineCount := 0;
  LocalCount := 0;
  Current := -1;
  ResultSlot := 0;
  ProgramName := -1;
  Unused := 0;
  Body := -1;

  { Точка входу — перехід через підпрограми до головної програми. }
  Emit($E9);
  ToMain := Size;
  EmitNumber(0, 4);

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
        akIdentifier: ProgramName := Child;
        akVarSection: DeclareVariables(Child, Unused);
        akRoutineDeclaration: CompileRoutine(Child);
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
    Land(ToMain);
    Emit3($49, $89, $E7);        { mov r15, rsp }
    Emit3($48, $81, $EC);        { sub rsp, imm32 }
    EmitNumber(16 * ((4 * VariableCount + 15) div 16), 4);
    for I := 1 to VariableCount do
    begin
      Emit3($41, $C7, $87);      { mov dword [r15+d32], 0 }
      EmitNumber(LongWord(-4 * I), 4);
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
