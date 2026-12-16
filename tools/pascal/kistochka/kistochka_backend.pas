{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Власний бекенд Кісточки: x86-64, без libc.

  Навіщо. Досі Кісточка видавала текст Pascal і просила FPC його
  зібрати. Це робило її транслятором, а не компілятором, і тягло в
  кожен бінарник 446 КБ рантайму FPC.

  Тут вона видає асемблер GNU і збирається через as + ld. Жодного
  libc: вихід і вивід — прямими системними викликами Linux.

  Що підтримано: цілі, змінні, + - * div mod, присвоєння, WriteLn,
  if/while. Це рівно стільки, щоб довести ланцюг
  «джерело → машинний код → працює» і порівняти поведінку.

  Чого немає: записів, масивів, рядків, викликів користувача. Вони є в
  дереві й у перевірці типів, але не тут. Краще назвати це вголос, ніж
  змовчати.
}
unit kistochka_backend;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, kistochka_ast, kistochka_symbols, kistochka_lexer;

type
  PTextBuffer = ^TTextBuffer;
  TTextBuffer = record
    Text: PChar;
    Length: LongInt;
    Capacity: LongInt;
    Overflow: Boolean;
  end;

  PBackend = ^TBackend;
  TBackend = record
    Buf: TTextBuffer;
    Ast: PAst;
    Source: PChar;
    Labels: LongInt;
    Unsupported: LongInt;
    { Зсув глобальної змінної в .bss, за іменем у джерелі. }
    VarNames: array of record
      Off, Len: LongInt;
      Slot: LongInt;
    end;
  end;

procedure BeInit(var B: TBackend; Ast: PAst; const Source: PChar;
  Buf: PTextBuffer);
function BeGenerate(var B: TBackend): Boolean;
function BeUnsupported(const B: TBackend): LongInt;

implementation

procedure BufInit(var T: TTextBuffer; Storage: PChar; Cap: LongInt);
begin
  T.Text := Storage; T.Length := 0; T.Capacity := Cap; T.Overflow := False;
  if Cap > 0 then Storage[0] := #0;
end;

procedure Emit(var B: TBackend; const S: string);
var I: LongInt;
begin
  for I := 1 to Length(S) do
  begin
    if B.Buf.Length + 1 >= B.Buf.Capacity then
    begin
      B.Buf.Overflow := True;
      Exit;
    end;
    B.Buf.Text[B.Buf.Length] := S[I];
    Inc(B.Buf.Length);
    B.Buf.Text[B.Buf.Length] := #0;
  end;
end;

procedure BeInit(var B: TBackend; Ast: PAst; const Source: PChar;
  Buf: PTextBuffer);
begin
  B.Ast := Ast; B.Source := Source; B.Labels := 0; B.Unsupported := 0;
  SetLength(B.VarNames, 0);
  BufInit(B.Buf, Buf^.Text, Buf^.Capacity);
end;

function BeUnsupported(const B: TBackend): LongInt;
begin
  Result := B.Unsupported;
end;

function NameOf(var B: TBackend; Id: TNodeId): string;
var N: TNode; I: LongInt;
begin
  Result := '';
  N := AstNode(B.Ast^, Id);
  for I := 0 to N.NameLen - 1 do
    Result := Result + B.Source[N.NameOff + I];
end;

{ Змінні — глобальні, кожна отримує 8 байт у .bss. }
{ Слот шукаємо за ТЕКСТОМ імені, а не за зсувом у джерелі. Кожне
  вживання «x» — окремий токен зі своїм зсувом, тому порівняння за
  зсувом давало кожному входженню власний слот: присвоєння писало в
  один, читання брало з іншого, і програма друкувала 0. }
function SameName(const B: TBackend; A, BOff, Len: LongInt): Boolean;
var I: LongInt;
begin
  for I := 0 to Len - 1 do
    if B.Source[A + I] <> B.Source[BOff + I] then
      Exit(False);
  Result := True;
end;

function SlotOf(var B: TBackend; Off, Len: LongInt): LongInt;
var I: LongInt;
begin
  for I := 0 to High(B.VarNames) do
    if (B.VarNames[I].Len = Len) and SameName(B, B.VarNames[I].Off, Off, Len) then
      Exit(B.VarNames[I].Slot);
  I := Length(B.VarNames);
  SetLength(B.VarNames, I + 1);
  B.VarNames[I].Off := Off;
  B.VarNames[I].Len := Len;
  B.VarNames[I].Slot := I * 8;
  Result := I * 8;
end;

function SlotOfName(var B: TBackend; Id: TNodeId): LongInt;
var N: TNode;
begin
  N := AstNode(B.Ast^, Id);
  Result := SlotOf(B, N.NameOff, N.NameLen);
end;

function NewLabel(var B: TBackend): LongInt;
begin
  Inc(B.Labels); Result := B.Labels;
end;

function Expr(var B: TBackend; Id: TNodeId): Boolean; forward;

function Expr(var B: TBackend; Id: TNodeId): Boolean;
var N, L, R: TNode; Op: string; V: LongInt;
begin
  Result := True;
  if Id = NoNode then Exit(False);
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkInteger:
      begin
        V := LongInt(N.Value);
        Emit(B, '  mov $' + IntToStr(V) + ', %rax' + LineEnding);
      end;
    nkIdentifier:
      begin
        Emit(B, '  mov v' + IntToStr(SlotOfName(B, Id)) + '(%rip), %rax' + LineEnding);
      end;
    nkUnaryMinus:
      begin
        Expr(B, N.Left);
        Emit(B, '  neg %rax' + LineEnding);
      end;
    nkEq, nkNe, nkLt, nkLe, nkGt, nkGe:
      begin
        { Порівняння дає 0 або 1 у %rax: cmp + setcc + movzbq. }
        Expr(B, N.Left);
        Emit(B, '  push %rax' + LineEnding);
        Expr(B, N.Right);
        Emit(B, '  mov %rax, %rcx' + LineEnding);
        Emit(B, '  pop %rax' + LineEnding);
        Emit(B, '  cmp %rcx, %rax' + LineEnding);
        case N.Kind of
          nkEq: Op := '  sete %al';
          nkNe: Op := '  setne %al';
          nkLt: Op := '  setl %al';
          nkLe: Op := '  setle %al';
          nkGt: Op := '  setg %al';
        else
          Op := '  setge %al';
        end;
        Emit(B, Op + LineEnding);
        Emit(B, '  movzbq %al, %rax' + LineEnding);
      end;
    nkAdd, nkSub, nkMul, nkIntDiv, nkMod:
      begin
        Expr(B, N.Left);
        Emit(B, '  push %rax' + LineEnding);
        Expr(B, N.Right);
        Emit(B, '  mov %rax, %rcx' + LineEnding);
        Emit(B, '  pop %rax' + LineEnding);
        case N.Kind of
          nkAdd: Op := '  add %rcx, %rax';
          nkSub: Op := '  sub %rcx, %rax';
          nkMul: Op := '  imul %rcx, %rax';
          nkIntDiv: Op := '  cqo' + LineEnding + '  idiv %rcx';
        else
          Op := '  cqo' + LineEnding + '  idiv %rcx' + LineEnding + '  mov %rdx, %rax';
        end;
        Emit(B, Op + LineEnding);
      end;
  else
    Inc(B.Unsupported);
    Emit(B, '  mov $0, %rax   # не підтримано: вид ' + IntToStr(Ord(N.Kind)) + LineEnding);
    Result := False;
  end;
end;

procedure Stmt(var B: TBackend; Id: TNodeId); forward;

procedure StmtChain(var B: TBackend; Id: TNodeId);
var Cur: TNodeId; N: TNode;
begin
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(B.Ast^, Cur);
    Stmt(B, Cur);
    Cur := N.Next;
  end;
end;

procedure Stmt(var B: TBackend; Id: TNodeId);
var N: TNode; L1, L2: LongInt;
begin
  if Id = NoNode then Exit;
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkAssign:
      begin
        Expr(B, N.Right);
        Emit(B, '  mov %rax, v' + IntToStr(SlotOfName(B, N.Left)) + '(%rip)' + LineEnding);
      end;
    nkCallStmt:
      begin
        { WriteLn(x) — єдиний виклик, який бекенд знає. }
        if N.Right <> NoNode then
        begin
          Expr(B, N.Right);
          Emit(B, '  call print_int' + LineEnding);
        end
        else
          Emit(B, '  call print_nl' + LineEnding);
      end;
    nkCompound:
      StmtChain(B, N.Left);
    nkIf:
      begin
        Expr(B, N.Left);
        L1 := NewLabel(B);
        Emit(B, '  test %rax, %rax' + LineEnding);
        Emit(B, '  jz .L' + IntToStr(L1) + LineEnding);
        Stmt(B, N.Right);
        if N.ElseBody <> NoNode then
        begin
          L2 := NewLabel(B);
          Emit(B, '  jmp .L' + IntToStr(L2) + LineEnding);
          Emit(B, '.L' + IntToStr(L1) + ':' + LineEnding);
          Stmt(B, N.ElseBody);
          Emit(B, '.L' + IntToStr(L2) + ':' + LineEnding);
        end
        else
          Emit(B, '.L' + IntToStr(L1) + ':' + LineEnding);
      end;
    nkWhile:
      begin
        L1 := NewLabel(B);
        L2 := NewLabel(B);
        Emit(B, '.L' + IntToStr(L1) + ':' + LineEnding);
        Expr(B, N.Left);
        Emit(B, '  test %rax, %rax' + LineEnding);
        Emit(B, '  jz .L' + IntToStr(L2) + LineEnding);
        Stmt(B, N.Right);
        Emit(B, '  jmp .L' + IntToStr(L1) + LineEnding);
        Emit(B, '.L' + IntToStr(L2) + ':' + LineEnding);
      end;
  else
    Inc(B.Unsupported);
    Emit(B, '  # не підтримано: оператор ' + IntToStr(Ord(N.Kind)) + LineEnding);
  end;
end;

function BeGenerate(var B: TBackend): Boolean;
var Id: TNodeId; N: TNode; I: LongInt; Body: TNodeId;
begin
  Body := NoNode;
  Emit(B, '.globl _start' + LineEnding);
  Emit(B, '.text' + LineEnding);
  Emit(B, '_start:' + LineEnding);

  { Змінні збираємо до тіла, щоб .bss знав усі слоти. }
  Id := B.Ast^.Root;
  while Id <> NoNode do
  begin
    N := AstNode(B.Ast^, Id);
    if N.Kind = nkVarDecl then
    begin
      I := N.Left;
      while I <> NoNode do
      begin
        SlotOfName(B, I);
        I := AstNode(B.Ast^, I).Next;
      end;
    end
    else if N.Kind = nkCompound then
      Body := Id;
    Id := N.Next;
  end;

  if Body <> NoNode then
    StmtChain(B, AstNode(B.Ast^, Body).Left);

  Emit(B, '  mov $60, %rax' + LineEnding);
  Emit(B, '  xor %rdi, %rdi' + LineEnding);
  Emit(B, '  syscall' + LineEnding);

  { Друкує ціле з %rax десятковим, потім перевід рядка. }
  Emit(B, 'print_int:' + LineEnding);
  Emit(B, '  lea buf(%rip), %rsi' + LineEnding);
  Emit(B, '  add $31, %rsi' + LineEnding);
  Emit(B, '  movb $10, (%rsi)' + LineEnding);
  Emit(B, '  mov $1, %rcx' + LineEnding);
  Emit(B, '  mov $10, %r8' + LineEnding);
  Emit(B, '  test %rax, %rax' + LineEnding);
  Emit(B, '  jns .Lpi' + LineEnding);
  Emit(B, '  neg %rax' + LineEnding);
  Emit(B, '  push %rax' + LineEnding);
  Emit(B, '  movb $45, %al' + LineEnding);
  Emit(B, '  dec %rsi' + LineEnding);
  Emit(B, '  mov %al, (%rsi)' + LineEnding);
  Emit(B, '  inc %rcx' + LineEnding);
  Emit(B, '  pop %rax' + LineEnding);
  Emit(B, '.Lpi:' + LineEnding);
  Emit(B, '  xor %rdx, %rdx' + LineEnding);
  Emit(B, '  div %r8' + LineEnding);
  Emit(B, '  add $48, %dl' + LineEnding);
  Emit(B, '  dec %rsi' + LineEnding);
  Emit(B, '  mov %dl, (%rsi)' + LineEnding);
  Emit(B, '  inc %rcx' + LineEnding);
  Emit(B, '  test %rax, %rax' + LineEnding);
  Emit(B, '  jnz .Lpi' + LineEnding);
  Emit(B, '  mov %rcx, %rdx' + LineEnding);
  Emit(B, '  mov $1, %rax' + LineEnding);
  Emit(B, '  mov $1, %rdi' + LineEnding);
  Emit(B, '  syscall' + LineEnding);
  Emit(B, '  ret' + LineEnding);

  Emit(B, 'print_nl:' + LineEnding);
  Emit(B, '  lea buf(%rip), %rsi' + LineEnding);
  Emit(B, '  movb $10, (%rsi)' + LineEnding);
  Emit(B, '  mov $1, %rax' + LineEnding);
  Emit(B, '  mov $1, %rdi' + LineEnding);
  Emit(B, '  mov $1, %rdx' + LineEnding);
  Emit(B, '  syscall' + LineEnding);
  Emit(B, '  ret' + LineEnding);

  Emit(B, '.bss' + LineEnding);
  Emit(B, 'buf: .skip 32' + LineEnding);
  for I := 0 to High(B.VarNames) do
    Emit(B, 'v' + IntToStr(B.VarNames[I].Slot) + ': .skip 8' + LineEnding);

  Result := not B.Buf.Overflow;
end;

end.
