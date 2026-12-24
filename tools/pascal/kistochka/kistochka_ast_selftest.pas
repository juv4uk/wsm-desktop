{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фіксованої AST-арени Кісточки. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

{ SysUtils тут не потрібен: єдине, що з нього брали - GetTickCount64.
  Для діагностичного заміру читаємо повний 64-бітний TSC через rdtsc.
  Якщо гіпервізор або міграція між ядрами дасть немонотонні значення,
  замір позначається недійсним, але це не змінює результат AST-перевірок.
  Так самотест лишається в підмножині Кісточки. }
uses
  kistochka_ast;

{ rdtscp повертає повний TSC у edx:eax. Асемблерний фрагмент лише
  записує обидві половини через var-параметри; склеювання QWord лишається
  звичайним Pascal-кодом, щоб не виходити за обмежений asm-профіль Кісточки. }
procedure ReadTicks(var LowPart, HighPart: LongWord); cdecl;
  assembler; nostackframe;
asm
  rdtscp
  mov dword ptr [rdi], eax
  mov dword ptr [rsi], edx
end;

function Ticks: QWord;
var
  LowPart, HighPart: LongWord;
begin
  ReadTicks(LowPart, HighPart);
  Result := (QWord(HighPart) shl 32) or LowPart;
end;

var
  Arena: TAstArena;
  RootId, ParentA, ParentB, BinaryId, LeftId, RightId: TAstNodeId;
  MiddleId, LeafId, NodeId: TAstNodeId;
  FarId: TAstNodeId;
  FuzzSeed: LongWord;
  FuzzDisagreements: LongInt;
  FuzzAccepted: LongInt;
  FuzzRejected: LongInt;
  I: LongInt;
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: PChar; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;


{ TSC може бути немонотонним у віртуальній машині або після міграції потоку.
  Не перетворюємо від'ємну різницю на велике unsigned-число: явно відхиляємо
  такий замір. Це лише діагностика, не умова успіху AST-самотесту. }
function TryTicksDelta(Started, Finished: QWord;
  out Delta: QWord): Boolean;
begin
  Delta := 0;
  if Finished < Started then
    Exit(False);
  Delta := Finished - Started;
  Result := True;
end;

procedure TestTicksDelta;
var
  Delta: QWord;
begin
  Check('TSC delta обчислює звичайний інтервал',
    TryTicksDelta(100, 150, Delta) and (Delta = 50));
  Check('TSC delta проходить колишню межу 32 біт',
    TryTicksDelta($FFFFFFFE, $100000003, Delta) and (Delta = 5));
  Check('TSC delta приймає нульовий інтервал',
    TryTicksDelta(5, 5, Delta) and (Delta = 0));
  Check('зворотний TSC відхиляється без unsigned-переповнення',
    (not TryTicksDelta(200, 199, Delta)) and (Delta = 0));
end;

function BenchmarkArena: LongInt;
const
  ArenaNodes = 4096;
  InitIterations = 5000;
  ValidateIterations = 1000;
var
  Started, Finished, InitElapsed, ValidateElapsed: QWord;
  InitTimerValid, ValidateTimerValid: Boolean;
  I: LongInt;
begin
  Result := 1;
  Started := Ticks;
  for I := 1 to InitIterations do
    AstInit(Arena, 0);
  Finished := Ticks;
  InitTimerValid := TryTicksDelta(Started, Finished, InitElapsed);

  AstInit(Arena, 0);
  for I := 1 to ArenaNodes do
  begin
    RootId := AstNewNode(Arena, akProgram, 0, 0, 0, 0);
    if RootId <> I - 1 then
      Exit;
  end;
  Started := Ticks;
  for I := 1 to ValidateIterations do
    if not AstValidate(Arena) then
      Exit;
  Finished := Ticks;
  ValidateTimerValid := TryTicksDelta(Started, Finished, ValidateElapsed);

  Write('AST_ARENA_BENCH init_iterations=', InitIterations,
    ' init_total_tsc=', InitElapsed,
    ' init_timer_valid=');
  if InitTimerValid then
    Write('yes')
  else
    Write('no');
  Write(' validate_iterations=', ValidateIterations,
    ' validate_total_tsc=', ValidateElapsed,
    ' validate_timer_valid=');
  if ValidateTimerValid then
    Write('yes')
  else
    Write('no');
  WriteLn(' nodes=', Arena.Count, ' timer=rdtsc64');
  Result := 0;
end;

procedure TestTreeAndSpans;
begin
  AstInit(Arena, 20);
  RootId := AstNewNode(Arena, akProgram, 0, 20, 0, 0);
  BinaryId := AstNewNode(Arena, akBinaryExpression, 5, 12, 0, 1);
  LeftId := AstNewNode(Arena, akIntegerLiteral, 5, 6, 17, 0);
  RightId := AstNewNode(Arena, akIntegerLiteral, 11, 12, 25, 0);

  Check('AST root створено', RootId = 0);
  Check('expression створено', BinaryId = 1);
  Check('лівий і правий вузли створено', (LeftId = 2) and (RightId = 3));

  Check('root приймає expression як дитину',
    AstAppendChild(Arena, RootId, BinaryId));
  Check('expression приймає лівий операнд',
    AstAppendChild(Arena, BinaryId, LeftId));
  Check('expression приймає правий операнд',
    AstAppendChild(Arena, BinaryId, RightId));

  Check('first/last child root збережено',
    (Arena.Nodes[RootId].FirstChild = BinaryId) and
    (Arena.Nodes[RootId].LastChild = BinaryId));
  Check('порядок операндів збережено',
    (Arena.Nodes[BinaryId].FirstChild = LeftId) and
    (Arena.Nodes[LeftId].NextSibling = RightId) and
    (Arena.Nodes[BinaryId].LastChild = RightId));
  Check('parent links збережено',
    (Arena.Nodes[BinaryId].Parent = RootId) and
    (Arena.Nodes[LeftId].Parent = BinaryId) and
    (Arena.Nodes[RightId].Parent = BinaryId));
  Check('source spans напіввідкриті й не виходять за межі',
    (Arena.Nodes[BinaryId].StartOffset = 5) and
    (Arena.Nodes[BinaryId].EndOffset = 12) and
    (Arena.Nodes[RightId].EndOffset = 12));
  Check('цілочисельне значення збережено',
    (Arena.Nodes[LeftId].Value = 17) and
    (Arena.Nodes[RightId].Value = 25));
  Check('побудоване AST проходить структурну перевірку',
    AstValidate(Arena));
end;

procedure TestSingleParent;
begin
  AstInit(Arena, 4);
  ParentA := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  ParentB := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);

  Check('перше приєднання дитини успішне',
    AstAppendChild(Arena, ParentA, NodeId));
  Check('вузол не можна приєднати до другого батька',
    not AstAppendChild(Arena, ParentB, NodeId));
  Check('повторне приєднання має точну помилку',
    Arena.Error = aeAlreadyAttached);
end;

procedure TestCycles;
begin
  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);

  Check('перший рівень дерева приєднано',
    AstAppendChild(Arena, RootId, MiddleId));
  Check('другий рівень дерева приєднано',
    AstAppendChild(Arena, MiddleId, LeafId));
  Check('самопосилання відхиляється',
    not AstAppendChild(Arena, LeafId, LeafId));
  Check('самопосилання має точну помилку',
    Arena.Error = aeCycle);

  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, MiddleId, LeafId);

  Check('цикл через предка відхиляється',
    not AstAppendChild(Arena, LeafId, RootId));
  Check('цикл через предка має точну помилку',
    Arena.Error = aeCycle);
end;

procedure TestCorruptTree;
begin
  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);
  Arena.Nodes[NodeId].Parent := RootId;
  Check('parent link without child membership is rejected',
    not AstValidate(Arena));
  { Предок далі по масиву з Parent поза ареною: обхід мусить відмовити,
    а не читати за межами. }
  Arena.Nodes[RootId].Parent := NodeId;
  Arena.Nodes[NodeId].Parent := KISTOCHKA_AST_MAX_NODES * 1000;
  Check('out-of-range ancestor link is rejected',
    not AstValidate(Arena));

  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akBlock, 1, 3, 0, 0);
  Arena.Nodes[RootId].NextSibling := NodeId;
  Check('unattached root cannot have a next sibling',
    not AstValidate(Arena));

  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akBlock, 1, 3, 0, 0);
  Arena.Nodes[RootId].Parent := NodeId;
  Arena.Nodes[RootId].FirstChild := NodeId;
  Arena.Nodes[RootId].LastChild := NodeId;
  Arena.Nodes[NodeId].Parent := RootId;
  Arena.Nodes[NodeId].FirstChild := RootId;
  Arena.Nodes[NodeId].LastChild := RootId;
  Check('parent cycle is rejected when child lists agree',
    not AstValidate(Arena));
end;

{ --- Зіпсована арена: усі поля-посилання вузла --- }

{ Ці перевірки збираються з -Cr (ціль kistochka-ast-selftest у Makefile):
  перевірка діапазону перетворює читання Arena.Nodes[id] з id поза
  0..Count-1 на виняток, тобто на падіння процесу. Без -Cr те саме
  читання тихо віддає сміття, і перевірка «відхилено» проходить навіть
  тоді, коли насправді нічого не перевірено. Привід: у #3238 обхід
  ланцюжка предків читав Parent без перевірки id; ваду виправив коміт
  5d081e98, але жоден тест її не ловив, бо всі поля лишалися в межах
  фіксованого масиву. }

procedure BuildChain3;
begin
  AstInit(Arena, 12);
  RootId := AstNewNode(Arena, akProgram, 0, 12, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 11, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 10, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, MiddleId, LeafId);
end;

procedure BuildSiblings3;
begin
  AstInit(Arena, 12);
  RootId := AstNewNode(Arena, akProgram, 0, 12, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 6, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 7, 11, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, RootId, LeafId);
end;

procedure TestCorruptParentLinks;
begin
  FarId := KISTOCHKA_AST_MAX_NODES * 1000;

  BuildChain3;
  Check('ланцюжок з трьох вузлів проходить перевірку', AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[LeafId].Parent := Arena.Count;
  Check('батько одразу за останнім вузлом відхиляється',
    not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[LeafId].Parent := KISTOCHKA_AST_MAX_NODES;
  Check('батько на межі місткості арени відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[LeafId].Parent := FarId;
  Check('батько далеко за межею арени відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[LeafId].Parent := -2;
  Check('від''ємний батько, не KISTOCHKA_AST_NO_NODE, відхиляється',
    not AstValidate(Arena));

  { Другий ланцюжок предків веде за межу арени: саме цю форму мав #3238,
    коли Parent читався без перевірки id. }
  BuildChain3;
  Arena.Nodes[RootId].Parent := MiddleId;
  Arena.Nodes[MiddleId].Parent := FarId;
  Check('ланцюжок предків за межею арени відхиляється', not AstValidate(Arena));

  { Перше ж посилання за межею. }
  BuildChain3;
  Arena.Nodes[LeafId].Parent := FarId;
  Arena.Nodes[MiddleId].Parent := FarId;
  Check('два вузли з батьком за межею арени відхиляються',
    not AstValidate(Arena));

  { Вузол сам собі батько. }
  BuildChain3;
  Arena.Nodes[LeafId].Parent := LeafId;
  Check('вузол сам собі батько відхиляється', not AstValidate(Arena));

  { Цикл батьків з трьох вузлів. }
  BuildChain3;
  Arena.Nodes[RootId].Parent := LeafId;
  Check('цикл батьків з трьох вузлів відхиляється', not AstValidate(Arena));

  { Цикл батьків з двох вузлів. }
  BuildSiblings3;
  Arena.Nodes[MiddleId].Parent := LeafId;
  Arena.Nodes[LeafId].Parent := MiddleId;
  Check('цикл батьків з двох вузлів відхиляється', not AstValidate(Arena));
end;

procedure TestCorruptChildLinks;
begin
  FarId := KISTOCHKA_AST_MAX_NODES * 1000;

  BuildSiblings3;
  Check('дерево з двома сусідами проходить перевірку', AstValidate(Arena));

  { FirstChild і LastChild разом за межею: перевірка «або-або» проходить,
    тож обхід дітей справді читає id. }
  BuildChain3;
  Arena.Nodes[RootId].FirstChild := Arena.Count;
  Arena.Nodes[RootId].LastChild := Arena.Count;
  Check('перша дитина одразу за останнім вузлом відхиляється',
    not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[RootId].FirstChild := FarId;
  Arena.Nodes[RootId].LastChild := FarId;
  Check('перша дитина далеко за межею арени відхиляється',
    not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[RootId].FirstChild := -2;
  Arena.Nodes[RootId].LastChild := -2;
  Check('від''ємна перша дитина відхиляється', not AstValidate(Arena));

  { LastChild за межею при живому ланцюжку дітей. }
  BuildChain3;
  Arena.Nodes[RootId].LastChild := FarId;
  Check('остання дитина за межею арени відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[RootId].LastChild := KISTOCHKA_AST_NO_NODE;
  Check('перша дитина без останньої відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[RootId].FirstChild := KISTOCHKA_AST_NO_NODE;
  Check('остання дитина без першої відхиляється', not AstValidate(Arena));

  { Вузол сам собі дитина. }
  BuildChain3;
  Arena.Nodes[RootId].FirstChild := RootId;
  Arena.Nodes[RootId].LastChild := RootId;
  Check('вузол сам собі дитина відхиляється', not AstValidate(Arena));

  { Дитина, у якої Parent = KISTOCHKA_AST_NO_NODE. }
  BuildChain3;
  Arena.Nodes[MiddleId].FirstChild := RootId;
  Arena.Nodes[MiddleId].LastChild := RootId;
  Check('дитина без батька відхиляється', not AstValidate(Arena));
end;

procedure TestCorruptSiblingLinks;
begin
  FarId := KISTOCHKA_AST_MAX_NODES * 1000;

  BuildSiblings3;
  Arena.Nodes[LeafId].NextSibling := Arena.Count;
  Check('сусід одразу за останнім вузлом відхиляється', not AstValidate(Arena));

  BuildSiblings3;
  Arena.Nodes[LeafId].NextSibling := FarId;
  Check('сусід далеко за межею арени відхиляється', not AstValidate(Arena));

  BuildSiblings3;
  Arena.Nodes[LeafId].NextSibling := -2;
  Check('від''ємний сусід відхиляється', not AstValidate(Arena));

  { Сусід сам собі: ланцюжок дітей не замикається. }
  BuildSiblings3;
  Arena.Nodes[LeafId].NextSibling := LeafId;
  Check('сусід сам собі відхиляється', not AstValidate(Arena));

  { Цикл сусідів з двох вузлів. }
  BuildSiblings3;
  Arena.Nodes[LeafId].NextSibling := MiddleId;
  Check('цикл сусідів з двох вузлів відхиляється', not AstValidate(Arena));

  { Один вузол у ланцюжках дітей двох батьків. }
  BuildChain3;
  Arena.Nodes[MiddleId].NextSibling := LeafId;
  Arena.Nodes[RootId].LastChild := LeafId;
  Check('вузол у двох ланцюжках дітей відхиляється', not AstValidate(Arena));
end;

procedure TestCorruptArenaHeader;
begin
  BuildChain3;
  Arena.Count := KISTOCHKA_AST_MAX_NODES + 1;
  Check('Count більший за місткість арени відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Count := -1;
  Check('від''ємний Count відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Error := aeCorruptTree;
  Check('арена з помилкою не проходить перевірку', not AstValidate(Arena));

  BuildChain3;
  Arena.SourceLength := -1;
  Check('від''ємна довжина джерела відхиляється', not AstValidate(Arena));

  BuildChain3;
  Arena.Nodes[LeafId].EndOffset := Arena.SourceLength + 1;
  Check('span за кінцем джерела відхиляється', not AstValidate(Arena));
end;

{ --- Диференційний фуз зіпсованої арени --- }

{ Випадкова арена будується через сам API, тоді кілька полів-посилань
  псуються навмання, і AstValidate звіряється з наївним еталоном
  RefValidate. Еталон навмисно простий і повільний: повний обхід ланцюжка
  предків і ланцюжка дітей з лічильником кроків, без спільного стану з
  AstValidate. Розбіжність означає або ваду в перевірці, або ваду в
  еталоні. Падіння процесу під -Cr означає читання за межами арени.
  Генератор детермінований (LCG на 16 бітах), тож FPC-збірка й збірка
  Кісточкою дають той самий вивід. }

function NextRand: LongInt;
begin
  FuzzSeed := (FuzzSeed * 25173 + 13849) mod 65536;
  NextRand := FuzzSeed;
end;

{ Наївний еталон контракту AstValidate. Масиви тут на 16 вузлів, бо фуз
  будує не більше шести вузлів і не псує Count вище за 12. }
function RefValidate(const A: TAstArena): Boolean;
var
  I, C, Anc, Steps, NonRoot, Seen, Last: LongInt;
  ChildSeen: array[0..15] of Boolean;
begin
  RefValidate := False;
  if (A.Error <> aeNone) or (A.Count < 0) or (A.Count > 16) or
     (A.SourceLength < 0) then
    Exit;

  for I := 0 to A.Count - 1 do
    ChildSeen[I] := False;

  NonRoot := 0;
  Seen := 0;

  for I := 0 to A.Count - 1 do
  begin
    if (A.Nodes[I].StartOffset < 0) or
       (A.Nodes[I].EndOffset < A.Nodes[I].StartOffset) or
       (A.Nodes[I].EndOffset > A.SourceLength) then
      Exit;

    if A.Nodes[I].ExportNameOffset = -1 then
    begin
      if A.Nodes[I].ExportNameLength <> 0 then
        Exit;
    end
    else if (A.Nodes[I].Kind <> akRoutineDeclaration) or
            (A.Nodes[I].ExportNameOffset < 0) or
            (A.Nodes[I].ExportNameLength < 2) or
            (A.Nodes[I].ExportNameOffset > A.SourceLength -
              A.Nodes[I].ExportNameLength) then
      Exit;

    if (A.Nodes[I].Parent <> KISTOCHKA_AST_NO_NODE) and
       ((A.Nodes[I].Parent < 0) or (A.Nodes[I].Parent >= A.Count)) then
      Exit;

    if (A.Nodes[I].FirstChild = KISTOCHKA_AST_NO_NODE) <>
       (A.Nodes[I].LastChild = KISTOCHKA_AST_NO_NODE) then
      Exit;

    if A.Nodes[I].Parent = KISTOCHKA_AST_NO_NODE then
    begin
      if A.Nodes[I].NextSibling <> KISTOCHKA_AST_NO_NODE then
        Exit;
    end
    else
      NonRoot := NonRoot + 1;
  end;

  { Кожен ланцюжок предків мусить скінчитися на NO_NODE, а не зациклитися. }
  for I := 0 to A.Count - 1 do
  begin
    Anc := I;
    Steps := 0;
    while Anc <> KISTOCHKA_AST_NO_NODE do
    begin
      if (Anc < 0) or (Anc >= A.Count) then
        Exit;
      if Steps > A.Count then
        Exit;
      Anc := A.Nodes[Anc].Parent;
      Steps := Steps + 1;
    end;
  end;

  { Ланцюжки дітей: кожен вузол рівно в одному ланцюжку, останній
    збігається з LastChild. }
  for I := 0 to A.Count - 1 do
  begin
    C := A.Nodes[I].FirstChild;
    Last := KISTOCHKA_AST_NO_NODE;
    Steps := 0;
    while C <> KISTOCHKA_AST_NO_NODE do
    begin
      if (C < 0) or (C >= A.Count) then
        Exit;
      if A.Nodes[C].Parent <> I then
        Exit;
      if ChildSeen[C] then
        Exit;
      ChildSeen[C] := True;
      Seen := Seen + 1;
      Last := C;
      C := A.Nodes[C].NextSibling;
      Steps := Steps + 1;
      if Steps > A.Count then
        Exit;
    end;
    if Last <> A.Nodes[I].LastChild then
      Exit;
  end;

  if Seen <> NonRoot then
    Exit;

  RefValidate := True;
end;

{ Випадкове дерево через сам API. Вузли створюються підряд, тоді id
  перемішуються, і кожен наступний приєднується до випадкового вже
  приєднаного. Через перемішування батько може стояти й далі по масиву —
  саме та форма, у якій обхід предків у #3238 читав за межами арени:
  коли батько має менший id, його ланцюжок дітей перевіряється раніше й
  відмова трапляється до небезпечного читання. }
procedure BuildRandomArena;
var
  N, K, P, Pick, Tmp: LongInt;
  Order: array[0..7] of LongInt;
begin
  AstInit(Arena, 64);
  N := 2 + NextRand mod 5;
  for K := 0 to N - 1 do
  begin
    Order[K] := K;
    NodeId := AstNewNode(Arena, akBlock, 0, 1 + NextRand mod 8, 0, 0);
  end;
  for K := 1 to N - 1 do
  begin
    Pick := NextRand mod (K + 1);
    Tmp := Order[K];
    Order[K] := Order[Pick];
    Order[Pick] := Tmp;
  end;
  for K := 1 to N - 1 do
  begin
    P := NextRand mod K;
    AstAppendChild(Arena, Order[P], Order[K]);
  end;
end;

function FuzzValue(N: LongInt): LongInt;
var
  Pick: LongInt;
begin
  Pick := NextRand mod 9;
  case Pick of
    0: FuzzValue := KISTOCHKA_AST_NO_NODE;
    1: FuzzValue := -2;
    2: FuzzValue := N;
    3: FuzzValue := N + 1;
    4: FuzzValue := N + 500;
    5: FuzzValue := NextRand mod N;
    6: FuzzValue := KISTOCHKA_AST_MAX_NODES;
    7: FuzzValue := KISTOCHKA_AST_MAX_NODES * 1000;
  else
    FuzzValue := -3;
  end;
end;

procedure MutateArena;
var
  M, Mutations, N, I, Field, Value: LongInt;
begin
  N := Arena.Count;
  Mutations := 1 + NextRand mod 3;
  for M := 1 to Mutations do
  begin
    I := NextRand mod N;
    Field := NextRand mod 7;
    Value := FuzzValue(N);
    case Field of
      0: Arena.Nodes[I].Parent := Value;
      1: Arena.Nodes[I].FirstChild := Value;
      2: Arena.Nodes[I].LastChild := Value;
      3: Arena.Nodes[I].NextSibling := Value;
      4: Arena.Nodes[I].StartOffset := Value;
      5: Arena.Nodes[I].EndOffset := Value;
    else
      { Count лишається в межах еталонних масивів. }
      if (Value >= 0) and (Value <= 12) then
        Arena.Count := Value;
    end;
  end;
end;

procedure TestCorruptArenaFuzz;
const
  Iterations = 20000;
var
  Iter: LongInt;
  Got, Expect: Boolean;
begin
  FuzzSeed := 20261224;
  FuzzDisagreements := 0;
  FuzzAccepted := 0;
  FuzzRejected := 0;

  for Iter := 1 to Iterations do
  begin
    BuildRandomArena;
    MutateArena;
    Got := AstValidate(Arena);
    Expect := RefValidate(Arena);
    if Got then
      FuzzAccepted := FuzzAccepted + 1
    else
      FuzzRejected := FuzzRejected + 1;
    if Got <> Expect then
      FuzzDisagreements := FuzzDisagreements + 1;
  end;

  Check('фуз зіпсованої арени: AstValidate збігається з еталоном',
    FuzzDisagreements = 0);
  Check('фуз зіпсованої арени: обидві відповіді справді бувають',
    (FuzzAccepted > 0) and (FuzzRejected > 0));
  WriteLn('AST_CORRUPT_FUZZ iterations=', Iterations,
    ' accepted=', FuzzAccepted,
    ' rejected=', FuzzRejected,
    ' disagreements=', FuzzDisagreements);
end;

procedure TestInvalidSpan;
begin
  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 4, 3, 0, 0);
  Check('обернений source span відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка source span точна',
    Arena.Error = aeInvalidSpan);

  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 0, 11, 0, 0);
  Check('source span поза кінцем файла відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка межі source span точна',
    Arena.Error = aeInvalidSpan);
end;

procedure TestSparseArenaValidation;
var
  OneNode: TAstNodeId;
begin
  AstInit(Arena, 8);
  Check('empty arena validates', AstValidate(Arena));

  OneNode := AstNewNode(Arena, akBlock, 0, 8, 0, 0);
  Check('single node is allocated at zero', OneNode = 0);
  Check('single-node arena validates', AstValidate(Arena));

  { Data beyond Count is deliberately stale and invalid. }
  Arena.Nodes[1].StartOffset := -1;
  Arena.Nodes[1].Parent := KISTOCHKA_AST_MAX_NODES;
  Check('unused node slots are ignored', AstValidate(Arena));

  AstInit(Arena, 8);
  Check('reinitialized empty arena ignores stale nodes', AstValidate(Arena));
end;

procedure TestCapacity;
begin
  AstInit(Arena, 0);
  for I := 0 to KISTOCHKA_AST_MAX_NODES - 1 do
    NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check('full-capacity arena validates', AstValidate(Arena));

  Check('арена приймає рівно KISTOCHKA_AST_MAX_NODES вузлів',
    Arena.Count = KISTOCHKA_AST_MAX_NODES);
  Check('останній допустимий вузол створено',
    NodeId = KISTOCHKA_AST_MAX_NODES - 1);

  NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check('переповнення арени відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('переповнення має точну помилку',
    Arena.Error = aeCapacityExceeded);
end;

procedure TestBadInitialization;
begin
  AstInit(Arena, -1);
  Check('від''ємна довжина джерела відхиляється',
    Arena.Error = aeBadSourceLength);
  Check('після некоректної ініціалізації вузол не створюється',
    AstNewNode(Arena, akProgram, 0, 0, 0, 0) = KISTOCHKA_AST_NO_NODE);
end;

begin
  TestTicksDelta;
  TestTreeAndSpans;
  TestSingleParent;
  TestCycles;
  TestCorruptTree;
  TestCorruptParentLinks;
  TestCorruptChildLinks;
  TestCorruptSiblingLinks;
  TestCorruptArenaHeader;
  TestCorruptArenaFuzz;
  TestInvalidSpan;
  TestCapacity;
  TestBadInitialization;
  TestSparseArenaValidation;

  if Failures <> 0 then
  begin
    Write('Kistochka AST self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka AST self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;

  { Замір іде завжди, а не за ключем --bench: ключ вимагав ParamCount і
    ParamStr, яких у підмножині немає. Помилка структури AST лишається
    фатальною; немонотонний діагностичний таймер лише позначається недійсним. }
  if BenchmarkArena <> 0 then
    Halt(1);
end.
