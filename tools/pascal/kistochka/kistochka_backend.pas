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

  PSymTable = ^TSymbolTable;

  PBackend = ^TBackend;
  TBackend = record
    Buf: TTextBuffer;
    Ast: PAst;
    Source: PChar;
    Symbols: PSymTable;
    Labels: LongInt;
    Temps: LongInt;      { тимчасові слоти .bss для меж циклів }
    { Кадр поточної підпрограми: ім'я → зсув від %rbp. Порожній кадр
      означає, що ми в тілі програми й змінні глобальні. }
    Frame: array of record
      Off, Len: LongInt;
      Disp: LongInt;
    end;
    FrameSize: LongInt;
    InRoutine: Boolean;
    ConstDepth: LongInt;
    Unsupported: LongInt;
    { Зсув глобальної змінної в .bss, за іменем у джерелі. }
    { Підпрограми: ім'я → мітка. Виклики без рекурсії: параметри
      кладуться в ті самі слоти .bss, що й змінні. }
    Routines: array of record
      Off, Len: LongInt;
      LabelId: LongInt;
    end;
    VarNames: array of record
      Off, Len: LongInt;
      Slot: LongInt;
      Size: LongInt;
    end;
  end;

procedure BeInit(var B: TBackend; Ast: PAst; const Source: PChar;
  Symbols: PSymTable; Buf: PTextBuffer);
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
  Symbols: PSymTable; Buf: PTextBuffer);
begin
  B.Ast := Ast; B.Source := Source; B.Symbols := Symbols;
  B.Labels := 0; B.Temps := 0; B.Unsupported := 0;
  SetLength(B.VarNames, 0);
  SetLength(B.Routines, 0);
  SetLength(B.Frame, 0);
  B.FrameSize := 0;
  B.InRoutine := False;
  B.ConstDepth := 0;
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
  { Кожна змінна отримує фіксований відрізок у 256 байт. Це марнотратно
    на папері, але знімає цілий клас помилок: розкладку не треба
    рахувати двічі, і вона не залежить від порядку оголошень. Для
    підмножини, де масиви малі, це чесний обмін. }
  B.VarNames[I].Slot := I * 256;
  B.VarNames[I].Size := 256;
  Result := I * 256;
end;

function SlotOfName(var B: TBackend; Id: TNodeId): LongInt;
var N: TNode;
begin
  N := AstNode(B.Ast^, Id);
  Result := SlotOf(B, N.NameOff, N.NameLen);
end;

function NameEquals(const B: TBackend; A, BOff, Len: LongInt): Boolean; forward;
function SizeOfType(var B: TBackend; Id: TNodeId): LongInt; forward;

function RoutineLabel(var B: TBackend; Off, Len: LongInt): LongInt;
var I: LongInt;
begin
  for I := 0 to High(B.Routines) do
    if (B.Routines[I].Len = Len) and
       NameEquals(B, B.Routines[I].Off, Off, Len) then
      Exit(B.Routines[I].LabelId);
  I := Length(B.Routines);
  SetLength(B.Routines, I + 1);
  B.Routines[I].Off := Off;
  B.Routines[I].Len := Len;
  B.Routines[I].LabelId := 1000 + I;
  Result := B.Routines[I].LabelId;
end;

{ Зсув імені у кадрі поточної підпрограми; 0 = не в кадрі. }
function FrameDisp(var B: TBackend; Off, Len: LongInt; out Found: Boolean): LongInt;
var I: LongInt;
begin
  Found := False;
  Result := 0;
  if not B.InRoutine then Exit;
  for I := 0 to High(B.Frame) do
    if (B.Frame[I].Len = Len) and NameEquals(B, B.Frame[I].Off, Off, Len) then
    begin
      Found := True;
      Exit(B.Frame[I].Disp);
    end;
end;

{ Параметр живе у стеку виклику: 16(%rbp), 24(%rbp), … }
{ Параметр: зсув у БАЙТАХ від %rbp, а не номер. Запис як параметр
  займає кілька слів, і наступний параметр має йти за ним, а не через
  8 байт. }
function AddFrameParam(var B: TBackend; Off, Len: LongInt;
  ByteOff: LongInt): LongInt;
var Found: Boolean;
begin
  Result := FrameDisp(B, Off, Len, Found);
  if Found then Exit;
  SetLength(B.Frame, Length(B.Frame) + 1);
  B.Frame[High(B.Frame)].Off := Off;
  B.Frame[High(B.Frame)].Len := Len;
  B.Frame[High(B.Frame)].Disp := 16 + ByteOff;
  Result := B.Frame[High(B.Frame)].Disp;
end;

{ Локальна змінна в кадрі. Розмір беремо з ЇЇ ТИПУ, а не фіксовані
  8 байт: локальний array[0..4] of LongInt потребує 40, а з 8 він
  перезаписував збережений %rbp і адресу повернення — SIGSEGV. }
function AddFrameVar(var B: TBackend; Off, Len: LongInt; Size: LongInt): LongInt;
var Found: Boolean; Sz: LongInt;
begin
  Result := FrameDisp(B, Off, Len, Found);
  if Found then Exit;
  Sz := Size;
  if Sz < 8 then Sz := 8;
  Sz := (Sz + 7) and not 7;   { вирівнювання до 8 }
  B.FrameSize := B.FrameSize + Sz;
  SetLength(B.Frame, Length(B.Frame) + 1);
  B.Frame[High(B.Frame)].Off := Off;
  B.Frame[High(B.Frame)].Len := Len;
  B.Frame[High(B.Frame)].Disp := -B.FrameSize;
  Result := -B.FrameSize;
end;

{ Операнд для імені: або «-8(%rbp)» у кадрі, або «v0(%rip)» глобально. }
function VarRef(var B: TBackend; Id: TNodeId): string;
var N: TNode; Found: Boolean; D: LongInt;
begin
  N := AstNode(B.Ast^, Id);
  D := FrameDisp(B, N.NameOff, N.NameLen, Found);
  if Found then
    Result := IntToStr(D) + '(%rbp)'
  else
    Result := 'v' + IntToStr(SlotOf(B, N.NameOff, N.NameLen)) + '(%rip)';
end;

{ Чи ім'я — оголошена стала, і який вузол тримає її значення. }
function IsConstName(var B: TBackend; Id: TNodeId): Boolean; forward;
function ConstValueOf(var B: TBackend; Id: TNodeId): TNodeId; forward;

function IsName(const B: TBackend; Id: TNodeId; const S: string): Boolean;
var N: TNode; I: LongInt;
begin
  Result := False;
  if Id = NoNode then Exit;
  N := AstNode(B.Ast^, Id);
  if N.NameLen <> Length(S) then Exit;
  for I := 1 to Length(S) do
    if B.Source[N.NameOff + I - 1] <> S[I] then Exit;
  Result := True;
end;

function IsConstName(var B: TBackend; Id: TNodeId): Boolean;
var N: TNode; Sym: TSymbol; SymId: TSymbolId;
begin
  Result := False;
  if (B.Symbols = nil) or (Id = NoNode) then Exit;
  N := AstNode(B.Ast^, Id);
  SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
  if SymId = NoSymbol then Exit;
  Result := SymGet(B.Symbols^, SymId).Kind = skConst;
end;

function ConstValueOf(var B: TBackend; Id: TNodeId): TNodeId;
var N: TNode; Sym: TSymbol; SymId: TSymbolId;
begin
  Result := NoNode;
  if (B.Symbols = nil) or (Id = NoNode) then Exit;
  N := AstNode(B.Ast^, Id);
  SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
  if SymId = NoSymbol then Exit;
  Sym := SymGet(B.Symbols^, SymId);
  if Sym.DeclNode = NoNode then Exit;
  { У nkConstDecl Left — ім'я, Right — значення. }
  Result := AstNode(B.Ast^, Sym.DeclNode).Right;
end;

function NewLabel(var B: TBackend): LongInt;
begin
  Inc(B.Labels); Result := B.Labels;
end;

{ Розмір типу в байтах. Потрібен для розкладки записів і кроку
  індексації масивів. Невідомий тип дає 8 — «як машинне слово»: це
  безпечніше за 0, бо 0 зробив би всі поля за одним зсувом. }

{ Зсув поля в записі. -1 означає «поля немає». }
function FieldOffset(var B: TBackend; RecType: TNodeId;
  NameOff, NameLen: LongInt): LongInt; forward;

function Expr(var B: TBackend; Id: TNodeId): Boolean; forward;

function SizeOfType(var B: TBackend; Id: TNodeId): LongInt;
var N, F, Bnd, LoN, HiN: TNode; Cur: TNodeId; Total, ElemSz, Count: LongInt;
    Sym: TSymbol; SymId: TSymbolId;
begin
  Result := 8;
  if (Id = NoNode) or (B.Ast = nil) then Exit;
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkTypeNamed:
      if N.NameLen > 0 then
      begin
        { Іменований тип — через таблицю символів. }
        if B.Symbols = nil then Exit;
        SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
        if SymId = NoSymbol then Exit;
        Sym := SymGet(B.Symbols^, SymId);
        Result := SizeOfType(B, Sym.TypeNode);
      end
      else
        { УВАГА: цей бекенд тримає ВСІ цілі в 64-бітному регістрі й
          зберігає по 8 байт. Тому розмір тут — 8, а не паскалівський
          (LongInt = 4). Інакше крок індексації масиву був би 4, а
          запис — 8, і b[1] читав би половину b[0].
          Це свідоме спрощення підмножини, а не помилка розкладки. }
        case TTokenKind(LongInt(N.Value)) of
          tkChar, tkBoolean: Result := 8;
        else
          Result := 8;
        end;
    nkTypePointer:
      Result := 8;
    nkTypeRecord:
      begin
        Total := 0;
        Cur := N.Left;
        while Cur <> NoNode do
        begin
          F := AstNode(B.Ast^, Cur);
          Total := Total + SizeOfType(B, F.Right);
          Cur := F.Next;
        end;
        if Total > 0 then Result := Total;
      end;
    nkTypeArray:
      begin
        { Розмір масиву = елемент × кількість. Раніше повертався лише
          розмір елемента, тому локальний array[0..4] отримував 8 байт
          замість 40 і перезаписував збережений %rbp — SIGSEGV.
          Кількість рахуємо зі сталих меж; якщо межі не сталі —
          лишаємо один елемент і кажемо про це лічильником. }
        ElemSz := SizeOfType(B, N.Left);
        Count := 0;
        if N.Right <> NoNode then
        begin
          Bnd := AstNode(B.Ast^, N.Right);
          if (Bnd.Left <> NoNode) and (Bnd.Right <> NoNode) then
          begin
            LoN := AstNode(B.Ast^, Bnd.Left);
            HiN := AstNode(B.Ast^, Bnd.Right);
            if (LoN.Kind = nkInteger) and (HiN.Kind = nkInteger) and
               (HiN.Value >= LoN.Value) then
              Count := LongInt(HiN.Value) - LongInt(LoN.Value) + 1;
          end;
        end;
        if Count > 0 then
          Result := ElemSz * Count
        else
        begin
          Inc(B.Unsupported);
          Result := ElemSz;
        end;
      end;
  end;
end;

function NameEquals(const B: TBackend; A, BOff, Len: LongInt): Boolean;
var I: LongInt;
begin
  for I := 0 to Len - 1 do
    if B.Source[A + I] <> B.Source[BOff + I] then Exit(False);
  Result := True;
end;

function FieldOffset(var B: TBackend; RecType: TNodeId;
  NameOff, NameLen: LongInt): LongInt;
var N, F, NameNode: TNode; Cur, NameId: TNodeId; Off, FieldSz: LongInt;
    Sym: TSymbol; SymId: TSymbolId;
begin
  Result := -1;
  if (RecType = NoNode) or (B.Ast = nil) then Exit;
  N := AstNode(B.Ast^, RecType);
  { Іменований тип веде до справжнього запису. }
  if N.Kind = nkTypeNamed then
  begin
    if B.Symbols = nil then Exit;
    SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
    if SymId = NoSymbol then Exit;
    Sym := SymGet(B.Symbols^, SymId);
    Exit(FieldOffset(B, Sym.TypeNode, NameOff, NameLen));
  end;
  if N.Kind <> nkTypeRecord then Exit;
  Off := 0;
  Cur := N.Left;
  while Cur <> NoNode do
  begin
    F := AstNode(B.Ast^, Cur);
    { «A, B: LongInt» — це ДВА поля, кожне по 8 байт, а не одне.
      Раніше всі імена групи отримували той самий зсув, і A з B були
      однією ділянкою пам'яті. }
    FieldSz := SizeOfType(B, F.Right);
    NameId := F.Left;
    while NameId <> NoNode do
    begin
      NameNode := AstNode(B.Ast^, NameId);
      if (NameNode.NameLen = NameLen) and
         NameEquals(B, NameNode.NameOff, NameOff, NameLen) then
        Exit(Off);
      Off := Off + FieldSz;
      NameId := NameNode.Next;
    end;
    Cur := F.Next;
  end;
end;

{ Оголошений тип змінної — через таблицю символів. NoNode, якщо не
  знайдено: тоді працюємо як з машинним словом. }
{ Ширина й знаковість типу: 1, 2, 4 або 8 байт. Невідомий — 4,
  бо LongInt у цій підмножині найпоширеніший. }
procedure TypeWidth(var B: TBackend; TypeId: TNodeId;
  out W: LongInt; out Signed: Boolean); forward;

{ Обрізати %rax до ширини типу. Без цього Byte не загортається за
  модулем 256, а LongInt не переповнюється на 2^31 — саме та група
  розбіжностей, яку знайшла перевірка. }
procedure Normalize(var B: TBackend; TypeId: TNodeId); forward;

procedure TypeWidth(var B: TBackend; TypeId: TNodeId;
  out W: LongInt; out Signed: Boolean);
var N: TNode; Sym: TSymbol; SymId: TSymbolId;
begin
  W := 4; Signed := True;
  if (TypeId = NoNode) or (B.Ast = nil) then Exit;
  N := AstNode(B.Ast^, TypeId);
  if N.Kind = nkTypeNamed then
  begin
    if N.NameLen > 0 then
    begin
      if B.Symbols = nil then Exit;
      SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
      if SymId = NoSymbol then Exit;
      Sym := SymGet(B.Symbols^, SymId);
      TypeWidth(B, Sym.TypeNode, W, Signed);
      Exit;
    end;
    case TTokenKind(LongInt(N.Value)) of
      tkByte: begin W := 1; Signed := False; end;
      tkChar, tkBoolean: begin W := 1; Signed := False; end;
      tkWord: begin W := 2; Signed := False; end;
      tkLongWord: begin W := 4; Signed := False; end;
      tkQWord: begin W := 8; Signed := False; end;
      tkLongInt: begin W := 4; Signed := True; end;
      tkInt64: begin W := 8; Signed := True; end;
    end;
  end;
end;

procedure Normalize(var B: TBackend; TypeId: TNodeId);
var W: LongInt; Sg: Boolean;
begin
  TypeWidth(B, TypeId, W, Sg);
  case W of
    1:
      if Sg then Emit(B, '  movsbq %al, %rax' + LineEnding)
      else Emit(B, '  movzbq %al, %rax' + LineEnding);
    2:
      if Sg then Emit(B, '  movswq %ax, %rax' + LineEnding)
      else Emit(B, '  movzwq %ax, %rax' + LineEnding);
    4:
      if Sg then Emit(B, '  movslq %eax, %rax' + LineEnding)
      else Emit(B, '  movl %eax, %eax' + LineEnding);
  end;
end;

function VarTypeNode(var B: TBackend; Id: TNodeId): TNodeId;
var N: TNode; Sym: TSymbol; SymId: TSymbolId;
begin
  Result := NoNode;
  if B.Symbols = nil then Exit;
  N := AstNode(B.Ast^, Id);
  SymId := SymLookup(B.Symbols^, N.NameOff, N.NameLen, B.Source);
  if SymId = NoSymbol then Exit;
  Sym := SymGet(B.Symbols^, SymId);
  Result := Sym.TypeNode;
end;

{ Адреса lvalue в %rax: ім'я, поле, елемент масиву. }
function AddrOf(var B: TBackend; Id: TNodeId): Boolean; forward;
function EmitArgs(var B: TBackend; Id: TNodeId): LongInt; forward;

function EmitArgs(var B: TBackend; Id: TNodeId): LongInt;
var Cur: TNodeId; N: TNode; Sz, W: LongInt;
begin
  Result := 0;
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(B.Ast^, Cur);
    Sz := SizeOfType(B, VarTypeNode(B, Cur));
    if Sz > 8 then
    begin
      { Запис передається ЦІЛКОМ. Раніше йшло лише перше слово, і
        Q.Y у калі читав сусідню пам'ять замість другого поля.
        Слова пушимо у зворотному порядку, щоб слово 0 опинилось
        на 16(%rbp). }
      AddrOf(B, Cur);
      Emit(B, '  mov %rax, %r10' + LineEnding);
      W := (Sz + 7) div 8;
      while W > 0 do
      begin
        Dec(W);
        Emit(B, '  mov ' + IntToStr(W * 8) + '(%r10), %rax' + LineEnding);
        Emit(B, '  push %rax' + LineEnding);
        Inc(Result);
      end;
    end
    else
    begin
      Expr(B, Cur);
      Emit(B, '  push %rax' + LineEnding);
      Inc(Result);
    end;
    Cur := N.Next;
  end;
end;

function Expr(var B: TBackend; Id: TNodeId): Boolean;
var N, L, R: TNode; Op: string; V: LongInt; Cnt: LongInt;
begin
  Result := True;
  if Id = NoNode then Exit(False);
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkInteger:
      begin
        { Літерал — 64-бітний. LongInt(N.Value) різав його до 32 біт:
          3000000000 ставало -1294967296. }
        Emit(B, '  mov $' + IntToStr(Int64(N.Value)) + ', %rax' + LineEnding);
      end;
    nkIdentifier:
      begin
        { Ім'я може бути СТАЛОЮ, а не змінною. Раніше SlotOf створював
          для нього слот у .bss, той лишався нулем, і «x := N» тихо
          давало 0 замість значення сталої. }
        if IsConstName(B, Id) then
        begin
          if B.ConstDepth < 16 then
          begin
            Inc(B.ConstDepth);
            Expr(B, ConstValueOf(B, Id));
            Dec(B.ConstDepth);
          end
          else
            Emit(B, '  mov $0, %rax' + LineEnding);
        end
        else
          Emit(B, '  mov ' + VarRef(B, Id) + ', %rax' + LineEnding);
      end;
    nkField, nkIndex:
      begin
        AddrOf(B, Id);
        Emit(B, '  mov (%rax), %rax' + LineEnding);
      end;
    nkCall:
      begin
        { Аргументи — у стек зліва направо; калee їх знімає у свої
          слоти. Далі результат функції читаємо з її слота. }
        Cnt := EmitArgs(B, N.Right);
        L := AstNode(B.Ast^, N.Left);
        Emit(B, '  call f' + IntToStr(RoutineLabel(B, L.NameOff, L.NameLen)) + LineEnding);
        { Аргументи лишились у стеку — калee читає їх за %rbp, але не
          прибирає. Без цього стек ріс на кожному виклику, і pop у
          виразі знімав аргумент замість збереженого операнда: 5!
          давало 4!. }
        if Cnt > 0 then
          Emit(B, '  add $' + IntToStr(Cnt * 8) + ', %rsp' + LineEnding);
        { Результат уже в %rax — калee поклав його перед ret. Читати
          «слот функції» тут не можна: у кадрі він знищений при
          поверненні, а глобальний слот не оновлювався взагалі. Саме
          це давало 0 замість 120 у рекурсивному факторіалі. }
      end;
    nkUnaryMinus:
      begin
        Expr(B, N.Left);
        Emit(B, '  neg %rax' + LineEnding);
      end;
    nkTrue:
      Emit(B, '  mov $1, %rax' + LineEnding);
    nkFalse, nkNil:
      Emit(B, '  mov $0, %rax' + LineEnding);
    nkCast:
      begin
        { Приведення типу: обчислити й обрізати до ширини цілі. }
        Expr(B, N.Left);
        case TTokenKind(LongInt(N.Value)) of
          tkByte: Emit(B, '  movzbq %al, %rax' + LineEnding);
          tkWord: Emit(B, '  movzwq %ax, %rax' + LineEnding);
          tkLongWord: Emit(B, '  movl %eax, %eax' + LineEnding);
          tkLongInt: Emit(B, '  movslq %eax, %rax' + LineEnding);
          tkChar: Emit(B, '  movzbq %al, %rax' + LineEnding);
        end;
      end;
    nkUnaryAt:
      begin
        { @x — адреса, а не значення. }
        AddrOf(B, N.Left);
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
        { Беззнакові — setb/setbe/seta/setae. Правило FPC: якщо хоч
          один операнд беззнаковий, порівняння беззнакове. }
        if N.UnsignedCmp then
          case N.Kind of
            nkEq: Op := '  sete %al';
            nkNe: Op := '  setne %al';
            nkLt: Op := '  setb %al';
            nkLe: Op := '  setbe %al';
            nkGt: Op := '  seta %al';
          else
            Op := '  setae %al';
          end
        else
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
    nkAnd, nkOr, nkXor:
      begin
        Expr(B, N.Left);
        Emit(B, '  push %rax' + LineEnding);
        Expr(B, N.Right);
        Emit(B, '  mov %rax, %rcx' + LineEnding);
        Emit(B, '  pop %rax' + LineEnding);
        case N.Kind of
          nkAnd: Op := '  and %rcx, %rax';
          nkOr: Op := '  or %rcx, %rax';
        else
          Op := '  xor %rcx, %rax';
        end;
        Emit(B, Op + LineEnding);
        Emit(B, '  movslq %eax, %rax' + LineEnding);
      end;
    nkUnaryNot:
      begin
        { У Pascal «not» перевантажене: для цілих це ПОБІТОВЕ
          заперечення (not 0 = -1), для Boolean — логічне. FPC вибирає
          за типом операнда, а бекенд типів не знає.
          Тому робимо побітове — воно збігається з FPC для цілих.
          НАСЛІДОК, названий вголос: «not true» дасть -2, а не False.
          Для Boolean потрібна передача типу в бекенд — наступний крок. }
        Expr(B, N.Left);
        if N.Logical then
        begin
          { Логічне заперечення для Boolean: 0 → 1, інакше 0. }
          Emit(B, '  test %rax, %rax' + LineEnding);
          Emit(B, '  sete %al' + LineEnding);
          Emit(B, '  movzbq %al, %rax' + LineEnding);
        end
        else
          Emit(B, '  not %rax' + LineEnding);
      end;
    nkShl, nkShr:
      begin
        { Зсув: кількість у %cl. shr — ЛОГІЧНИЙ (shrq), як у FPC:
          -8 shr 1 = 9223372036854775804, не -4. }
        Expr(B, N.Left);
        Emit(B, '  push %rax' + LineEnding);
        Expr(B, N.Right);
        Emit(B, '  mov %rax, %rcx' + LineEnding);
        Emit(B, '  pop %rax' + LineEnding);
        { shr у FPC — ЛОГІЧНИЙ зсув 32-бітного значення: -8 як
          unsigned 32 біти = 4294967288, >>1 = 2147483644. Тому спершу
          обнуляємо старші 32 біти (movl %eax,%eax), а вже потім зсуваємо.
          Для shl навпаки: зсуваємо, потім знаково розширюємо. }
        if N.Kind = nkShl then
        begin
          Emit(B, '  shl %cl, %rax' + LineEnding);
          Emit(B, '  movslq %eax, %rax' + LineEnding);
        end
        else
        begin
          Emit(B, '  movl %eax, %eax' + LineEnding);
          Emit(B, '  shr %cl, %rax' + LineEnding);
        end;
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
          nkIntDiv: Op := '  test %rcx, %rcx' + LineEnding +
            '  jz div_zero' + LineEnding + '  cqo' + LineEnding + '  idiv %rcx';
        else
          Op := '  test %rcx, %rcx' + LineEnding + '  jz div_zero' + LineEnding +
            '  cqo' + LineEnding + '  idiv %rcx' + LineEnding + '  mov %rdx, %rax';
        end;
        Emit(B, Op + LineEnding);
      end;
  else
    Inc(B.Unsupported);
    Emit(B, '  mov $0, %rax   # unsupported node ' + IntToStr(Ord(N.Kind)) + LineEnding);
    Result := False;
  end;
end;

function AddrOf(var B: TBackend; Id: TNodeId): Boolean;
var N, Base: TNode; Off, ElemSize, LowB: LongInt; TN, ArrN, Bnd: TNodeId;
begin
  Result := True;
  if Id = NoNode then Exit(False);
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkIdentifier:
      Emit(B, '  lea ' + VarRef(B, Id) + ', %rax' + LineEnding);
    nkField:
      begin
        { Адреса бази + зсув поля. }
        AddrOf(B, N.Left);
        { Зсув уже обчислено ПЕРЕВІРКОЮ ТИПІВ і записано у вузол.
          Це єдиний надійний шлях: для параметрів і локальних таблиця
          символів на час кодогенерації вже не містить імені, тому
          пошук за іменем давав 0 для КОЖНОГО поля — і всі поля запису
          лягали на одну ділянку. }
        if N.FieldSet then
          Off := N.FieldOff
        else
        begin
          TN := VarTypeNode(B, N.Left);
          Base := AstNode(B.Ast^, N.Right);
          Off := FieldOffset(B, TN, Base.NameOff, Base.NameLen);
        end;
        if Off < 0 then
        begin
          Inc(B.Unsupported);
          Emit(B, '  # field not found' + LineEnding);
          Exit(False);
        end;
        if Off > 0 then
          Emit(B, '  add $' + IntToStr(Off) + ', %rax' + LineEnding);
      end;
    nkIndex:
      begin
        { Адреса бази + (індекс - нижня межа) * розмір елемента. }
        AddrOf(B, N.Left);
        Emit(B, '  push %rax' + LineEnding);
        Expr(B, N.Right);
        Emit(B, '  mov %rax, %rcx' + LineEnding);
        Emit(B, '  pop %rax' + LineEnding);
        { Розмір елемента й нижню межу беремо з ВУЗЛА — їх обчислила
          перевірка типів. Для локального масиву таблиця символів уже
          не містить імені, і пошук давав LowB=0: A[3] при array[1..3]
          писав у збережений %rbp, звідси SIGSEGV у рекурсії. }
        ElemSize := 8;
        LowB := 0;
        if N.IdxSet then
        begin
          ElemSize := N.ElemSize;
          LowB := N.LowBnd;
        end;
        TN := VarTypeNode(B, N.Left);
        if (not N.IdxSet) and (TN <> NoNode) then
        begin
          ArrN := TN;
          if AstNode(B.Ast^, ArrN).Kind = nkTypeArray then
          begin
            ElemSize := SizeOfType(B, AstNode(B.Ast^, ArrN).Left);
            Bnd := AstNode(B.Ast^, ArrN).Right;
            if Bnd <> NoNode then
              LowB := LongInt(AstNode(B.Ast^, AstNode(B.Ast^, Bnd).Left).Value);
          end;
        end;
        { Зсув від нижньої межі згортаємо у ВІДНІМАННЯ ВІД АДРЕСИ,
          а не окремою інструкцією sub: (i - lo) * es = i*es - lo*es,
          і lo*es — стала. Нуль зайвих інструкцій на доступ. }
        if ElemSize <> 1 then
          Emit(B, '  imul $' + IntToStr(ElemSize) + ', %rcx' + LineEnding);
        Emit(B, '  add %rcx, %rax' + LineEnding);
        if (LowB <> 0) and (ElemSize > 0) then
          Emit(B, '  sub $' + IntToStr(LowB * ElemSize) + ', %rax' + LineEnding);
      end;
  else
    Inc(B.Unsupported);
    Emit(B, '  # addr unsupported' + LineEnding);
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
var N, L, Br, C: TNode; L1, L2, Cnt, SelTmp, EndLbl, ElseLbl, SkipLbl, K: LongInt;
    BranchId, ConstId, ArgCur: TNodeId;
    BrLabels: array of LongInt;
begin
  if Id = NoNode then Exit;
  N := AstNode(B.Ast^, Id);
  case N.Kind of
    nkAssign:
      begin
        { Значення рахуємо ПЕРШИМ і кладемо в стек: обчислення адреси
          може зіпсувати %rax. }
        Expr(B, N.Right);
        Normalize(B, VarTypeNode(B, N.Left));
        if AstNode(B.Ast^, N.Left).Kind = nkIdentifier then
          Emit(B, '  mov %rax, ' + VarRef(B, N.Left) + LineEnding)
        else
        begin
          Emit(B, '  push %rax' + LineEnding);
          AddrOf(B, N.Left);
          Emit(B, '  pop %rcx' + LineEnding);
          Emit(B, '  mov %rcx, (%rax)' + LineEnding);
        end;
      end;
    nkCallStmt:
      begin
        { WriteLn — вбудований; усе інше — виклик користувацької
          підпрограми. }
        if IsName(B, N.Left, 'WriteLn') or IsName(B, N.Left, 'Write') then
        begin
          if N.Right <> NoNode then
          begin
            { WriteLn(a, b) — усі аргументи, а не лише перший. Раніше
              ланцюжок не обходився, і «WriteLn(a, 9)» друкувало саме a. }
            ArgCur := N.Right;
            while ArgCur <> NoNode do
            begin
              Expr(B, ArgCur);
              Emit(B, '  call print_int' + LineEnding);
              ArgCur := AstNode(B.Ast^, ArgCur).Next;
            end;
            { Один перевід рядка на весь WriteLn, а не на кожен
              аргумент: FPC друкує «WriteLn(a, 9)» як «59», не «5» і «9»
              з нового рядка. }
            Emit(B, '  call print_nl' + LineEnding);
          end
          else
            Emit(B, '  call print_nl' + LineEnding);
        end
        else
        begin
          Cnt := EmitArgs(B, N.Right);
          L := AstNode(B.Ast^, N.Left);
          Emit(B, '  call f' + IntToStr(RoutineLabel(B, L.NameOff, L.NameLen)) + LineEnding);
          if Cnt > 0 then
            Emit(B, '  add $' + IntToStr(Cnt * 8) + ', %rsp' + LineEnding);
        end;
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
    nkCase:
      begin
        { Селектор кладемо в тимчасовий слот: тіла гілок псують %rax,
          тому кожна перевірка перечитує його. }
        Inc(B.Temps);
        SelTmp := B.Temps;
        Expr(B, N.Left);
        Emit(B, '  mov %rax, tmp' + IntToStr(SelTmp) + '(%rip)' + LineEnding);
        EndLbl := NewLabel(B);
        ElseLbl := NewLabel(B);

        { Ланцюжок гілок: для кожної — своя мітка. }
        SetLength(BrLabels, 0);
        BranchId := N.Right;
        while BranchId <> NoNode do
        begin
          SetLength(BrLabels, Length(BrLabels) + 1);
          BrLabels[High(BrLabels)] := NewLabel(B);
          Br := AstNode(B.Ast^, BranchId);
          ConstId := Br.Left;
          while ConstId <> NoNode do
          begin
            C := AstNode(B.Ast^, ConstId);
            if C.Kind = nkCaseRange then
            begin
              { Діапазон: a <= x <= b. Два порівняння, бо одним не
                обійтись. }
              Emit(B, '  mov tmp' + IntToStr(SelTmp) + '(%rip), %rax' + LineEnding);
              Expr(B, C.Left);
              Emit(B, '  mov %rax, %rcx' + LineEnding);
              Emit(B, '  mov tmp' + IntToStr(SelTmp) + '(%rip), %rax' + LineEnding);
              Emit(B, '  cmp %rcx, %rax' + LineEnding);
              SkipLbl := NewLabel(B);
              Emit(B, '  jl .L' + IntToStr(SkipLbl) + LineEnding);
              Expr(B, C.Right);
              Emit(B, '  mov %rax, %rcx' + LineEnding);
              Emit(B, '  mov tmp' + IntToStr(SelTmp) + '(%rip), %rax' + LineEnding);
              Emit(B, '  cmp %rcx, %rax' + LineEnding);
              Emit(B, '  jle .L' + IntToStr(BrLabels[High(BrLabels)]) + LineEnding);
              Emit(B, '.L' + IntToStr(SkipLbl) + ':' + LineEnding);
            end
            else
            begin
              Expr(B, ConstId);
              Emit(B, '  mov %rax, %rcx' + LineEnding);
              Emit(B, '  mov tmp' + IntToStr(SelTmp) + '(%rip), %rax' + LineEnding);
              Emit(B, '  cmp %rcx, %rax' + LineEnding);
              Emit(B, '  je .L' + IntToStr(BrLabels[High(BrLabels)]) + LineEnding);
            end;
            ConstId := C.Next;
          end;
          BranchId := Br.Next;
        end;
        Emit(B, '  jmp .L' + IntToStr(ElseLbl) + LineEnding);

        { Тіла гілок. }
        BranchId := N.Right;
        K := 0;
        while BranchId <> NoNode do
        begin
          Br := AstNode(B.Ast^, BranchId);
          Emit(B, '.L' + IntToStr(BrLabels[K]) + ':' + LineEnding);
          Stmt(B, Br.Right);
          Emit(B, '  jmp .L' + IntToStr(EndLbl) + LineEnding);
          Inc(K);
          BranchId := Br.Next;
        end;

        Emit(B, '.L' + IntToStr(ElseLbl) + ':' + LineEnding);
        if N.ElseBody <> NoNode then
          { ElseBody у case — ланцюжок. Читати один вузол означало
            виконати лише перший оператор гілки. }
          StmtChain(B, N.ElseBody);
        Emit(B, '.L' + IntToStr(EndLbl) + ':' + LineEnding);
      end;

    nkFor:
      begin
        { Межу обчислюємо ОДИН раз і кладемо в тимчасовий слот: FPC
          робить саме так, і повторне обчислення розійшлося б із ним,
          якби тіло змінювало межу. }
        Inc(B.Temps);
        L1 := NewLabel(B);
        L2 := NewLabel(B);
        Expr(B, N.FromNode);
        Emit(B, '  mov %rax, ' + VarRef(B, N.Left) + LineEnding);
        Expr(B, N.ToNode);
        Emit(B, '  mov %rax, tmp' + IntToStr(B.Temps) + '(%rip)' + LineEnding);
        Emit(B, '.L' + IntToStr(L1) + ':' + LineEnding);
        Emit(B, '  mov ' + VarRef(B, N.Left) + ', %rax' + LineEnding);
        Emit(B, '  cmp tmp' + IntToStr(B.Temps) + '(%rip), %rax' + LineEnding);
        if N.Value = 1 then
          Emit(B, '  jl .L' + IntToStr(L2) + LineEnding)
        else
          Emit(B, '  jg .L' + IntToStr(L2) + LineEnding);
        Stmt(B, N.Right);
        if N.Value = 1 then
          Emit(B, '  subq $1, ' + VarRef(B, N.Left) + LineEnding)
        else
          Emit(B, '  addq $1, ' + VarRef(B, N.Left) + LineEnding);
        Emit(B, '  jmp .L' + IntToStr(L1) + LineEnding);
        Emit(B, '.L' + IntToStr(L2) + ':' + LineEnding);
      end;

    nkRepeat:
      begin
        L1 := NewLabel(B);
        Emit(B, '.L' + IntToStr(L1) + ':' + LineEnding);
        StmtChain(B, N.Left);
        Expr(B, N.Right);
        Emit(B, '  test %rax, %rax' + LineEnding);
        Emit(B, '  jz .L' + IntToStr(L1) + LineEnding);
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
    Emit(B, '  # unsupported stmt ' + IntToStr(Ord(N.Kind)) + LineEnding);
  end;
end;

{ Чи має підпрограма тіло. Оголошення з секції interface тіла не
  мають — для них не можна генерувати ні мітки, ні ret. }
function HasBody(var B: TBackend; RoutineId: TNodeId): Boolean;
var N: TNode; Walk: TNodeId;
begin
  Result := False;
  N := AstNode(B.Ast^, RoutineId);
  if N.Left = NoNode then Exit;
  Walk := AstNode(B.Ast^, N.Left).Next;
  while Walk <> NoNode do
  begin
    if AstNode(B.Ast^, Walk).Kind = nkCompound then
      Exit(True);
    if AstNode(B.Ast^, Walk).Kind = nkAssemblerStatement then
    begin
      Inc(B.Unsupported);
      Exit(False);
    end;
    Walk := AstNode(B.Ast^, Walk).Next;
  end;
end;

function BeGenerate(var B: TBackend): Boolean;
var Id: TNodeId; N, P: TNode; I, K, Cnt, Lbl, Seen: LongInt;
    Body, PId, Target, Walk, NmId: TNodeId; TotalParams: LongInt;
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
      if N.InitExpr <> NoNode then
        Inc(B.Unsupported);
      I := N.Left;
      while I <> NoNode do
      begin
        SlotOfName(B, I);
        I := AstNode(B.Ast^, I).Next;
      end;
    end
    else if N.Kind = nkRoutineDecl then
    begin
      { Ім'я підпрограми теж дістає слот: для function це результат. }
      SlotOfName(B, N.Left);
      PId := N.Params;
      while PId <> NoNode do
      begin
        P := AstNode(B.Ast^, PId);
        NmId := P.Left;
        while NmId <> NoNode do
        begin
          SlotOfName(B, NmId);
          NmId := AstNode(B.Ast^, NmId).Next;
        end;
        PId := P.Next;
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

  { Тіла підпрограм. Тепер із СПРАВЖНІМ кадром стека: параметри
    лежать у стеку виклику, локальні — нижче %rbp. Тому рекурсія
    працює: кожен виклик має власні копії. }
  Id := B.Ast^.Root;
  while Id <> NoNode do
  begin
    N := AstNode(B.Ast^, Id);
    if (N.Kind = nkRoutineDecl) and HasBody(B, Id) then
    begin
      Lbl := RoutineLabel(B, AstNode(B.Ast^, N.Left).NameOff,
        AstNode(B.Ast^, N.Left).NameLen);
      Emit(B, 'f' + IntToStr(Lbl) + ':' + LineEnding);
      Emit(B, '  push %rbp' + LineEnding);
      Emit(B, '  mov %rsp, %rbp' + LineEnding);

      { Кадр: спершу параметри (додатні зсуви), потім локальні. }
      SetLength(B.Frame, 0);
      B.FrameSize := 0;
      B.InRoutine := True;
      { Аргументи пушаться зліва направо, тому ПЕРШИЙ опиняється
        найглибше, а останній — на 16(%rbp). Зсув параметра тому
        рахуємо від кінця: param0 → 16 + (Total-1)*8.
        Раніше порядок був обернений: Sub(10,3) давало -7. }
      Cnt := 0;
      PId := N.Params;
      while PId <> NoNode do
      begin
        P := AstNode(B.Ast^, PId);
        NmId := P.Left;
        while NmId <> NoNode do
        begin
          Inc(Cnt);
          NmId := AstNode(B.Ast^, NmId).Next;
        end;
        PId := P.Next;
      end;
      { Аргументи пушаться зліва направо, тому ПЕРШИЙ лежить
        найглибше. Зсув рахуємо від кінця, накопичуючи БАЙТИ: запис
        займає кілька слів і зсуває наступні параметри. }
      TotalParams := Cnt;
      Cnt := 0;
      PId := N.Params;
      while PId <> NoNode do
      begin
        P := AstNode(B.Ast^, PId);
        NmId := P.Left;
        while NmId <> NoNode do
        begin
          AddFrameParam(B, AstNode(B.Ast^, NmId).NameOff,
            AstNode(B.Ast^, NmId).NameLen, (TotalParams - 1 - Cnt) * 8);
          Inc(Cnt);
          NmId := AstNode(B.Ast^, NmId).Next;
        end;
        PId := P.Next;
      end;

      { Локальні — з ланцюжка оголошень під іменем підпрограми. }
      Walk := AstNode(B.Ast^, N.Left).Next;
      while Walk <> NoNode do
      begin
        if AstNode(B.Ast^, Walk).Kind = nkVarDecl then
        begin
          if AstNode(B.Ast^, Walk).InitExpr <> NoNode then
            Inc(B.Unsupported);
          NmId := AstNode(B.Ast^, Walk).Left;
          while NmId <> NoNode do
          begin
            AddFrameVar(B, AstNode(B.Ast^, NmId).NameOff,
              AstNode(B.Ast^, NmId).NameLen,
              SizeOfType(B, AstNode(B.Ast^, Walk).Right));
            NmId := AstNode(B.Ast^, NmId).Next;
          end;
        end;
        Walk := AstNode(B.Ast^, Walk).Next;
      end;

      { Слот результату для function — теж у кадрі. }
      if N.Value = 1 then
        AddFrameVar(B, AstNode(B.Ast^, N.Left).NameOff,
          AstNode(B.Ast^, N.Left).NameLen, 8);

      if B.FrameSize > 0 then
        Emit(B, '  sub $' + IntToStr(B.FrameSize) + ', %rsp' + LineEnding);

      { Тіло — складений оператор у ланцюжку під іменем. }
      Walk := AstNode(B.Ast^, N.Left).Next;
      while Walk <> NoNode do
      begin
        if AstNode(B.Ast^, Walk).Kind = nkCompound then
        begin
          StmtChain(B, AstNode(B.Ast^, Walk).Left);
          Break;
        end;
        Walk := AstNode(B.Ast^, Walk).Next;
      end;

      if N.Value = 1 then
        Emit(B, '  mov ' + VarRef(B, N.Left) + ', %rax' + LineEnding);
      Emit(B, '  mov %rbp, %rsp' + LineEnding);
      Emit(B, '  pop %rbp' + LineEnding);
      Emit(B, '  ret' + LineEnding);
      B.InRoutine := False;
      SetLength(B.Frame, 0);
    end;
    Id := N.Next;
  end;

  { Друкує ціле з %rax десятковим, потім перевід рядка. }
  { Друк цілого. Знак ставимо ПІСЛЯ цифр, а не перед: цифри пишуться
    вниз по пам'яті, і мінус, поставлений до циклу, опинявся ЗА числом
    («5-» замість «-5»). }
  Emit(B, 'print_int:' + LineEnding);
  Emit(B, '  lea buf(%rip), %rsi' + LineEnding);
  Emit(B, '  add $32, %rsi' + LineEnding);
  Emit(B, '  xor %ecx, %ecx' + LineEnding);
  Emit(B, '  mov $10, %r8' + LineEnding);
  Emit(B, '  xor %r9d, %r9d' + LineEnding);
  Emit(B, '  test %rax, %rax' + LineEnding);
  Emit(B, '  jns .Lpi' + LineEnding);
  Emit(B, '  neg %rax' + LineEnding);
  Emit(B, '  mov $1, %r9d' + LineEnding);
  Emit(B, '.Lpi:' + LineEnding);
  Emit(B, '  xor %rdx, %rdx' + LineEnding);
  Emit(B, '  div %r8' + LineEnding);
  Emit(B, '  add $48, %dl' + LineEnding);
  Emit(B, '  dec %rsi' + LineEnding);
  Emit(B, '  mov %dl, (%rsi)' + LineEnding);
  Emit(B, '  inc %rcx' + LineEnding);
  Emit(B, '  test %rax, %rax' + LineEnding);
  Emit(B, '  jnz .Lpi' + LineEnding);
  Emit(B, '  test %r9d, %r9d' + LineEnding);
  Emit(B, '  jz .Lpw' + LineEnding);
  Emit(B, '  dec %rsi' + LineEnding);
  Emit(B, '  movb $45, (%rsi)' + LineEnding);
  Emit(B, '  inc %rcx' + LineEnding);
  Emit(B, '.Lpw:' + LineEnding);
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

  { Ділення на нуль: FPC завершується кодом 200 з повідомленням, а
    голий idiv дає SIGFPE (136). Повідомлення — ASCII, бо кирилиця в
    асемблері ламає as. }
  Emit(B, 'div_zero:' + LineEnding);
  Emit(B, '  mov $1, %rax' + LineEnding);
  Emit(B, '  mov $2, %rdi' + LineEnding);
  Emit(B, '  lea divmsg(%rip), %rsi' + LineEnding);
  Emit(B, '  mov $18, %rdx' + LineEnding);
  Emit(B, '  syscall' + LineEnding);
  Emit(B, '  mov $60, %rax' + LineEnding);
  Emit(B, '  mov $200, %rdi' + LineEnding);
  Emit(B, '  syscall' + LineEnding);

  Emit(B, '.section .rodata' + LineEnding);
  Emit(B, 'divmsg: .ascii "Runtime error 200"' + LineEnding);
  Emit(B, '  .byte 10' + LineEnding);

  Emit(B, '.bss' + LineEnding);
  Emit(B, 'buf: .skip 32' + LineEnding);
  for I := 0 to High(B.VarNames) do
    Emit(B, 'v' + IntToStr(B.VarNames[I].Slot) + ': .skip 256' + LineEnding);
  for I := 1 to B.Temps do
    Emit(B, 'tmp' + IntToStr(I) + ': .skip 8' + LineEnding);

  Result := not B.Buf.Overflow;
end;

end.
