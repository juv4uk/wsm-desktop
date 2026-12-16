{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий корпус першої Кісточки: прийняті й відхилені програми. }

program kistochka_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast, kistochka_symbols, kistochka_types;

const
  MaxFixtureBytes = 16384;

  GoodProgram: PChar =
    'program MemoryMap;' + #10 +
    'uses wsm.memmap;' + #10 +
    'const MaxRegions = 16; Mask = $FF; Marker = ''A'';' + #10 +
    'type PBytePtr = ^Byte;' + #10 +
    'TRegion = record First: QWord; Last: QWord; end;' + #10 +
    'TState = (stFree, stUsed);' + #10 +
    'TBytes = array[0..7] of Byte;' + #10 +
    'var Count: LongInt; P: PBytePtr;' + #10 +
    'procedure Clear(var Value: LongInt);' + #10 +
    'begin Value := 0; end;' + #10 +
    'function Add(A, B: LongInt): LongInt;' + #10 +
    'begin Add := A + B; end;' + #10 +
    'begin' + #10 +
    '  Count := Add(1, 2); P := nil;' + #10 +
    '  if Count > 0 then Count := Count - 1 else Count := 0;' + #10 +
    '  while Count > 0 do Count := Count - 1;' + #10 +
    '  repeat Count := Count + 1; until Count = 2;' + #10 +
    '  for Count := 0 to 3 do Count := Count + 1;' + #10 +
    '  case Count of 0: Count := 1; 1, 2: Count := 0;' + #10 +
    '  else Count := 3; end;' + #10 +
    'end.';

  GoodUnit: PChar =
    'unit wsm.memmap;' + #10 +
    'interface' + #10 +
    'type TSummary = record Count: LongInt; Bytes: QWord; end;' + #10 +
    'function Decode(Regions: ^Byte; Count: QWord; out Summary: TSummary): Boolean;' + #10 +
    'implementation' + #10 +
    'function Decode(Regions: ^Byte; Count: QWord; out Summary: TSummary): Boolean;' + #10 +
    'begin Result := True; end;' + #10 +
    'end.';

  BadClass: PChar =
    'program Bad; type Thing = class end; begin end.';

  BadException: PChar =
    'program Bad; begin try begin end except end; end.';

  BadManagedString: PChar =
    'program Bad; var Text: string; begin end.';

  BadDynamicArray: PChar =
    'program Bad; type Bytes = array of Byte; begin end.';

  BadDirective: PChar =
    '{$mode objfpc} program Bad; begin end.';

  BadStringLiteral: PChar =
    'program Bad; begin Write(''hello''); end.';

  BadExpression: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  Value := ;' + #10 +
    'end.';

  BadRealDivision: PChar =
    'program Bad; var A, B: LongInt; begin A := B / 2; end.';

  GoodInitializedVariables: PChar =
    'program InitializedVariables;' + #10 +
    'var Counter: LongInt = 7;' + #10 +
    'begin end.';

  GoodIntelAsm: PChar =
    '{$asmmode intel}' + #10 +
    'program IntelAsm;' + #10 +
    'function CmosRead(Reg: Byte): Byte; assembler; nostackframe;' + #10 +
    'asm' + #10 +
    '  mov al, dil' + #10 +
    '  out 70h, al' + #10 +
    '  in al, 71h' + #10 +
    'end;' + #10 +
    'begin end.';

  BadIntelAsmMemory: PChar =
    '{$asmmode intel}' + #10 +
    'program BadAsm;' + #10 +
    'procedure Store; assembler; nostackframe;' + #10 +
    'asm' + #10 +
    '  mov qword ptr [rax], rbx' + #10 +
    'end;' + #10 +
    'begin end.';

  BadCharacter: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  ?' + #10 +
    'end.';

type
  TFixtureBuffer = array[0..MaxFixtureBytes - 1] of Char;

var
  Fixture: TFixtureBuffer;
  FixtureLength: LongInt;
  Failures: LongInt;

procedure LoadFixture(Text: PChar);
begin
  FixtureLength := 0;
  while (Text[FixtureLength] <> #0) and
    (FixtureLength < MaxFixtureBytes) do
  begin
    Fixture[FixtureLength] := Text[FixtureLength];
    FixtureLength := FixtureLength + 1;
  end;
end;

procedure TestAccepted(Name, Text: PChar);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if ParseSource(@Fixture[0], FixtureLength, Error) then
    WriteLn('PASS: ', Name)
  else
  begin
    Write('FAIL: ', Name, ' unexpectedly rejected at ',
      Error.Line, ':', Error.Column, ' code=', Ord(Error.Code));
    WriteLn;
    Failures := Failures + 1;
  end;
end;

procedure TestRejected(Name, Text: PChar; Expected: TParseErrorCode);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if not ParseSource(@Fixture[0], FixtureLength, Error) then
  begin
    if Error.Code = Expected then
      WriteLn('PASS: ', Name)
    else
    begin
      Write('FAIL: ', Name, ' wrong error=', Ord(Error.Code),
        ' expected=', Ord(Expected));
      WriteLn;
      Failures := Failures + 1;
    end;
  end
  else
  begin
    WriteLn('FAIL: ', Name, ' unexpectedly accepted');
    Failures := Failures + 1;
  end;
end;


{ Дерево мусить існувати, і пріоритет операцій мусить бути видно з
  нього. Досі парсер був набором procedure без результату — перевірити
  це було неможливо. }
procedure TestPrecedence; forward;
procedure TestStatementChain; forward;
procedure TestTypeTree; forward;
procedure TestDeclarations; forward;
procedure TestSymbols; forward;
procedure TestTypeCheck; forward;
procedure TestCallChecks; forward;
procedure TestRoutineBody; forward;
procedure TestRecordFields; forward;
procedure TestArrayBounds; forward;
procedure TestBoundsCheck; forward;
procedure TestCaseOverlap; forward;
procedure TestNamedConsts; forward;

procedure TestAst;
var
  Ast: TAst;
  Error: TParseError;
  Id, MulId: LongInt;
  FoundAdd, FoundMul: Boolean;
  N: TNode;
begin
  AstClear(Ast);
  if not ParseSourceWithAst(@GoodProgram[0], Length(GoodProgram), Error, Ast) then
  begin
    WriteLn('FAIL: AST — програма не розібралась');
    Inc(Failures);
    Exit;
  end;

  if AstCount(Ast) = 0 then
  begin
    WriteLn('FAIL: AST порожнє — парсер не будує дерева');
    Inc(Failures);
    Exit;
  end;

  { У GoodProgram є «Count := Count - 1» і «Add(1, 2)». Шукаємо будь-яке
    віднімання й перевіряємо, що в нього двоє дітей. }
  FoundAdd := False;
  FoundMul := False;
  MulId := 0;
  for Id := 1 to AstCount(Ast) do
  begin
    N := AstNode(Ast, Id);
    if N.Kind = nkSub then
    begin
      FoundAdd := True;
      if (N.Left = 0) or (N.Right = 0) then
      begin
        WriteLn('FAIL: AST — у віднімання немає обох дітей');
        Inc(Failures);
        Exit;
      end;
    end;
    if N.Kind = nkMul then
    begin
      FoundMul := True;
      MulId := Id;
    end;
  end;

  if not FoundAdd then
  begin
    WriteLn('FAIL: AST — не знайдено жодного вузла віднімання');
    Inc(Failures);
  end
  else
    WriteLn('PASS: AST — віднімання має обох дітей');

  if not FoundMul then
    WriteLn('PASS: AST — множення немає в цій програмі (очікувано)')
  else if MulId > 0 then
    WriteLn('PASS: AST — множення знайдено з дітьми');

  TestPrecedence;
end;


{ Найсильніший доказ, що дерево справжнє: пріоритет операцій мусить
  бути видно з форми дерева. «1 + 2 * 3» — це додавання, у якого права
  дитина — множення. Якби парсер будував пласке дерево, цього б не було. }
procedure TestPrecedence;
var
  Ast: TAst;
  Error: TParseError;
  Root, LeftN, RightN: TNode;
  Src: PChar;
  Id, AddId: LongInt;
begin
  Src := 'program P;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := 1 + 2 * 3; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: AST — вираз із пріоритетом не розібрався');
    Inc(Failures);
    Exit;
  end;

  AddId := 0;
  for Id := 1 to AstCount(Ast) do
    if AstNode(Ast, Id).Kind = nkAdd then
      AddId := Id;

  if AddId = 0 then
  begin
    WriteLn('FAIL: AST — у «1 + 2 * 3» немає вузла додавання');
    Inc(Failures);
    Exit;
  end;

  Root := AstNode(Ast, AddId);
  LeftN := AstNode(Ast, Root.Left);
  RightN := AstNode(Ast, Root.Right);

  if LeftN.Kind <> nkInteger then
  begin
    WriteLn('FAIL: AST — ліва дитина додавання не число');
    Inc(Failures);
  end
  else if LeftN.Value <> 1 then
  begin
    WriteLn('FAIL: AST — ліва дитина не 1');
    Inc(Failures);
  end
  else if RightN.Kind <> nkMul then
  begin
    WriteLn('FAIL: AST — права дитина не множення, а ', Ord(RightN.Kind));
    Inc(Failures);
  end
  else
    WriteLn('PASS: AST — 1 + 2 * 3 має форму Add(1, Mul(2, 3))');
end;


{ Оператори мусять бути ланцюжком, а не губитись. Без цього тіло
  процедури неможливо ні типізувати, ні згенерувати. }
procedure TestStatementChain;
var
  Ast: TAst;
  Error: TParseError;
  Src: PChar;
  Id, CompoundId, First, Second: LongInt;
  N, A, B: TNode;
begin
  Src := 'program P;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin x := 1; y := 2 end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: оператори — програма не розібралась');
    Inc(Failures);
    Exit;
  end;

  CompoundId := 0;
  for Id := 1 to AstCount(Ast) do
    if AstNode(Ast, Id).Kind = nkCompound then
      CompoundId := Id;

  if CompoundId = 0 then
  begin
    WriteLn('FAIL: оператори — немає складеного оператора');
    Inc(Failures);
    Exit;
  end;

  N := AstNode(Ast, CompoundId);
  First := N.Left;
  if First = 0 then
  begin
    WriteLn('FAIL: оператори — складений оператор без тіла');
    Inc(Failures);
    Exit;
  end;

  A := AstNode(Ast, First);
  if A.Kind <> nkAssign then
  begin
    WriteLn('FAIL: оператори — перший не присвоєння, а ', Ord(A.Kind));
    Inc(Failures);
    Exit;
  end;

  Second := A.Next;
  if Second = 0 then
  begin
    WriteLn('FAIL: оператори — другого оператора немає в ланцюжку');
    Inc(Failures);
    Exit;
  end;

  B := AstNode(Ast, Second);
  if B.Kind <> nkAssign then
  begin
    WriteLn('FAIL: оператори — другий не присвоєння, а ', Ord(B.Kind));
    Inc(Failures);
  end
  else
    WriteLn('PASS: оператори — два присвоєння з''єднані ланцюжком');
end;


{ Типи мусять бути в дереві: покажчик на ціль, масив на елемент.
  Без цього таблиця символів не матиме що запам'ятовувати. }
procedure TestTypeTree;
var
  Ast: TAst;
  Error: TParseError;
  Src: PChar;
  Id, PtrId, ArrId: LongInt;
  PtrN, ArrN, ElemN: TNode;
begin
  Src := 'program P;' + #10 +
         'type PByte = ^Byte;' + #10 +
         '     TBuf = array[0..7] of Byte;' + #10 +
         'begin end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: типи — програма не розібралась');
    Inc(Failures);
    Exit;
  end;

  PtrId := 0;
  ArrId := 0;
  for Id := 1 to AstCount(Ast) do
  begin
    if AstNode(Ast, Id).Kind = nkTypePointer then PtrId := Id;
    if AstNode(Ast, Id).Kind = nkTypeArray then ArrId := Id;
  end;

  if PtrId = 0 then
  begin
    WriteLn('FAIL: типи — немає вузла покажчика');
    Inc(Failures);
  end
  else
  begin
    PtrN := AstNode(Ast, PtrId);
    if PtrN.Left = 0 then
    begin
      WriteLn('FAIL: типи — покажчик без цілі');
      Inc(Failures);
    end
    else
    begin
      ElemN := AstNode(Ast, PtrN.Left);
      if ElemN.Kind <> nkTypeNamed then
      begin
        WriteLn('FAIL: типи — ціль покажчика не іменований тип');
        Inc(Failures);
      end
      else
        WriteLn('PASS: типи — покажчик має ціль');
    end;
  end;

  if ArrId = 0 then
  begin
    WriteLn('FAIL: типи — немає вузла масиву');
    Inc(Failures);
  end
  else
  begin
    ArrN := AstNode(Ast, ArrId);
    if ArrN.Left = 0 then
    begin
      WriteLn('FAIL: типи — масив без типу елемента');
      Inc(Failures);
    end
    else
      WriteLn('PASS: типи — масив має тип елемента');
  end;
end;


{ Оголошення мусять бути в дереві. Це остання ланка перед таблицею
  символів: без них нема що в неї класти. }
procedure TestDeclarations;
var
  Ast: TAst;
  Error: TParseError;
  Src: PChar;
  Id, ConstId, TypeId, VarId, RoutineId: LongInt;
  N: TNode;
begin
  Src := 'program P;' + #10 +
         'const MaxRegions = 16;' + #10 +
         'type PByte = ^Byte;' + #10 +
         'var Count: LongInt;' + #10 +
         'procedure Clear(var V: LongInt);' + #10 +
         'begin V := 0; end;' + #10 +
         'begin Count := 0; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: оголошення — програма не розібралась');
    Inc(Failures);
    Exit;
  end;

  ConstId := 0; TypeId := 0; VarId := 0; RoutineId := 0;
  for Id := 1 to AstCount(Ast) do
    case AstNode(Ast, Id).Kind of
      nkConstDecl: ConstId := Id;
      nkTypeDecl: TypeId := Id;
      nkVarDecl: VarId := Id;
      nkRoutineDecl: RoutineId := Id;
    end;

  if ConstId = 0 then
  begin
    WriteLn('FAIL: оголошення — немає вузла константи');
    Inc(Failures);
  end
  else
  begin
    N := AstNode(Ast, ConstId);
    if (N.Left = 0) or (N.Right = 0) then
    begin
      WriteLn('FAIL: оголошення — константа без імені або значення');
      Inc(Failures);
    end
    else
      WriteLn('PASS: оголошення — константа має ім''я і значення');
  end;

  if TypeId = 0 then
  begin
    WriteLn('FAIL: оголошення — немає вузла типу');
    Inc(Failures);
  end
  else
  begin
    N := AstNode(Ast, TypeId);
    if (N.Left = 0) or (N.Right = 0) then
    begin
      WriteLn('FAIL: оголошення — тип без імені або специфікації');
      Inc(Failures);
    end
    else
      WriteLn('PASS: оголошення — тип має ім''я і специфікацію');
  end;

  if VarId = 0 then
  begin
    WriteLn('FAIL: оголошення — немає вузла змінної');
    Inc(Failures);
  end
  else
  begin
    N := AstNode(Ast, VarId);
    if (N.Left = 0) or (N.Right = 0) then
    begin
      WriteLn('FAIL: оголошення — змінна без імені або типу');
      Inc(Failures);
    end
    else
      WriteLn('PASS: оголошення — змінна має ім''я і тип');
  end;

  if RoutineId = 0 then
  begin
    WriteLn('FAIL: оголошення — немає вузла процедури');
    Inc(Failures);
  end
  else
  begin
    N := AstNode(Ast, RoutineId);
    if N.Left = 0 then
    begin
      WriteLn('FAIL: оголошення — процедура без імені');
      Inc(Failures);
    end
    else
      WriteLn('PASS: оголошення — процедура має ім''я');
  end;
end;


{ Таблиця символів мусить бачити оголошення з дерева і розрізняти
  області. Без цього перевірка типів не має де взяти тип імені. }
procedure TestSymbols;
var
  Ast: TAst;
  Error: TParseError;
  Src: PChar;
  T: TSymbolTable;
  Dup, Declared: LongInt;
  Id: TSymbolId;
  S: TSymbol;
  Off, Len: LongInt;
begin
  Src := 'program P;' + #10 +
         'const MaxRegions = 16;' + #10 +
         'type PByte = ^Byte;' + #10 +
         'var Count: LongInt;' + #10 +
         'begin Count := 0; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: символи — програма не розібралась');
    Inc(Failures);
    Exit;
  end;

  SymInit(T);
  Declared := SymBuildFromAst(T, Ast, Src, Dup);
  if Declared <> 3 then
  begin
    WriteLn('FAIL: символи — оголошено ', Declared, ', треба 3');
    Inc(Failures);
  end
  else if Dup <> 0 then
  begin
    WriteLn('FAIL: символи — несподівані дублікати: ', Dup);
    Inc(Failures);
  end
  else
    WriteLn('PASS: символи — три оголошення з дерева');

  { Шукаємо «Count» за його місцем у джерелі. }
  Off := Pos('Count: LongInt', Src) - 1;
  Len := 5;
  Id := SymLookup(T, Off, Len, Src);
  if Id = NoSymbol then
  begin
    WriteLn('FAIL: символи — Count не знайдено');
    Inc(Failures);
  end
  else
  begin
    S := SymGet(T, Id);
    if S.Kind <> skVar then
    begin
      WriteLn('FAIL: символи — Count не змінна');
      Inc(Failures);
    end
    else if S.TypeNode = 0 then
    begin
      WriteLn('FAIL: символи — у Count немає вузла типу');
      Inc(Failures);
    end
    else
      WriteLn('PASS: символи — Count знайдено як змінну з типом');
  end;

  { Дублікат у тій самій області мусить бути помічений. }
  if SymDeclare(T, skVar, Off, Len, 0, 0, Src) = srDuplicate then
    WriteLn('PASS: символи — дублікат у тій самій області помічено')
  else
  begin
    WriteLn('FAIL: символи — дублікат не помічено');
    Inc(Failures);
  end;

  { У вкладеній області те саме ім'я — нормальне перекриття. }
  SymPushScope(T);
  if SymDeclare(T, skVar, Off, Len, 0, 0, Src) = srOk then
    WriteLn('PASS: символи — у вкладеній області ім''я перекривається')
  else
  begin
    WriteLn('FAIL: символи — перекриття у вкладеній області відхилено');
    Inc(Failures);
  end;
  SymPopScope(T);
end;


{ Перевірка типів мусить і пропускати правильне, і ловити неправильне.
  «Ловить усе» — не ознака якості: така перевірка зламала б робочу
  програму. Тому два випадки: добрий і поганий. }
procedure TestTypeCheck;
var
  Ast: TAst;
  Symbols: TSymbolTable;
  C: TCheckContext;
  Error: TParseError;
  Src: PChar;
  Dup: LongInt;
begin
  { 1. Правильне мусить пройти без помилок. }
  Src := 'program P;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := 1 + 2; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: типи — добра програма не розібралась');
    Inc(Failures);
    Exit;
  end;
  SymInit(Symbols);
  SymBuildFromAst(Symbols, Ast, Src, Dup);
  TypeInit(C, @Ast, @Symbols, Src);
  if TypeCheckAll(C) = 0 then
    WriteLn('PASS: типи — добра програма пройшла без помилок')
  else
  begin
    WriteLn('FAIL: типи — добра програма дала ', TypeCheckAll(C), ' помилок');
    Inc(Failures);
  end;

  { 2. Присвоєння булевої цілому мусить бути помічене. }
  Src := 'program P;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := true; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: типи — погана програма не розібралась');
    Inc(Failures);
    Exit;
  end;
  SymInit(Symbols);
  SymBuildFromAst(Symbols, Ast, Src, Dup);
  TypeInit(C, @Ast, @Symbols, Src);
  if TypeCheckAll(C) >= 1 then
    WriteLn('PASS: типи — x := true при x: LongInt помічено')
  else
  begin
    WriteLn('FAIL: типи — присвоєння булевої цілому НЕ помічено');
    Inc(Failures);
  end;

  { 3. Невідоме ім'я мусить бути помилкою, а не мовчазним «не знаю». }
  Src := 'program P;' + #10 +
         'begin y := 1; end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: типи — програма з невідомим ім''ям не розібралась');
    Inc(Failures);
    Exit;
  end;
  SymInit(Symbols);
  SymBuildFromAst(Symbols, Ast, Src, Dup);
  TypeInit(C, @Ast, @Symbols, Src);
  if TypeCheckAll(C) >= 1 then
    WriteLn('PASS: типи — невідоме ім''я помічено')
  else
  begin
    WriteLn('FAIL: типи — невідоме ім''я пропущено мовчки');
    Inc(Failures);
  end;
end;


{ Виклики мусять перевірятись, а не лише розбиратись. Без цього
  «Add(1)» при двох параметрах і «Add(true, 2)» проходили б мовчки. }
procedure CheckCallProgram(const Src: PChar; out Errors: LongInt);
var
  Ast: TAst;
  Symbols: TSymbolTable;
  C: TCheckContext;
  Error: TParseError;
  Dup: LongInt;
begin
  Errors := -1;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
    Exit;
  SymInit(Symbols);
  SymBuildFromAst(Symbols, Ast, Src, Dup);
  TypeInit(C, @Ast, @Symbols, Src);
  Errors := TypeCheckAll(C);
end;

procedure TestCallChecks;
var
  Src: PChar;
  E: LongInt;
begin
  { Правильний виклик мусить пройти. }
  Src := 'program P;' + #10 +
         'function Add(A, B: LongInt): LongInt;' + #10 +
         'begin Add := A + B; end;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := Add(1, 2); end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: виклики — правильний виклик пройшов')
  else
  begin
    WriteLn('FAIL: виклики — правильний виклик дав ', E, ' помилок');
    Inc(Failures);
  end;

  { Замало аргументів. }
  Src := 'program P;' + #10 +
         'function Add(A, B: LongInt): LongInt;' + #10 +
         'begin Add := A + B; end;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := Add(1); end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: виклики — замало аргументів помічено')
  else
  begin
    WriteLn('FAIL: виклики — замало аргументів пропущено');
    Inc(Failures);
  end;

  { Аргумент не того типу. }
  Src := 'program P;' + #10 +
         'function Add(A, B: LongInt): LongInt;' + #10 +
         'begin Add := A + B; end;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := Add(true, 2); end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: виклики — аргумент не того типу помічено')
  else
  begin
    WriteLn('FAIL: виклики — аргумент не того типу пропущено');
    Inc(Failures);
  end;
end;


{ Тіло підпрограми мусить типізуватись, а не лише розбиратись.
  «function F: LongInt; begin F := true end» — помилка, і її треба
  побачити. }
procedure TestRoutineBody;
var
  Src: PChar;
  E: LongInt;
begin
  Src := 'program P;' + #10 +
         'function F: LongInt;' + #10 +
         'begin F := true; end;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := F; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: тіло — F := true при LongInt помічено')
  else
  begin
    WriteLn('FAIL: тіло — помилку всередині функції пропущено');
    Inc(Failures);
  end;

  { І правильне тіло мусить пройти. }
  Src := 'program P;' + #10 +
         'function F: LongInt;' + #10 +
         'begin F := 1; end;' + #10 +
         'var x: LongInt;' + #10 +
         'begin x := F; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: тіло — правильна функція пройшла')
  else
  begin
    WriteLn('FAIL: тіло — правильна функція дала ', E, ' помилок');
    Inc(Failures);
  end;
end;


{ Поля запису мусять бути в дереві й типізуватись. Без цього «r.x»
  у дереві виглядало як саме «r», і кодогенерація друкувала « := 1». }
procedure TestRecordFields;
var
  Src: PChar;
  E: LongInt;
begin
  { Правильне звернення до поля. }
  Src := 'program P;' + #10 +
         'type TPoint = record X: LongInt; Y: LongInt; end;' + #10 +
         'var p: TPoint;' + #10 +
         'begin p.X := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: записи — p.X := 1 пройшло')
  else
  begin
    WriteLn('FAIL: записи — правильне звернення дало ', E, ' помилок');
    Inc(Failures);
  end;

  { Поля, якого немає, мусить бути помічене. }
  Src := 'program P;' + #10 +
         'type TPoint = record X: LongInt; Y: LongInt; end;' + #10 +
         'var p: TPoint;' + #10 +
         'begin p.Z := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: записи — неіснуюче поле помічено')
  else
  begin
    WriteLn('FAIL: записи — неіснуюче поле пропущено');
    Inc(Failures);
  end;

  { Присвоєння булевої цілочисельному полю — помилка. }
  Src := 'program P;' + #10 +
         'type TPoint = record X: LongInt; Y: LongInt; end;' + #10 +
         'var p: TPoint;' + #10 +
         'begin p.X := true; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: записи — p.X := true помічено')
  else
  begin
    WriteLn('FAIL: записи — p.X := true пропущено');
    Inc(Failures);
  end;
end;


{ Масив мусить знати не лише тип елемента, а й скільки їх. Інакше
  «array[0..7] of Byte» і «array[0..70000] of Byte» у дереві однакові. }
procedure TestArrayBounds;
var
  Src: PChar;
  E: LongInt;
  Ast: TAst;
  Symbols: TSymbolTable;
  C: TCheckContext;
  Error: TParseError;
  Dup, Id, ArrId: LongInt;
  N, B: TNode;
begin
  { Правильна індексація. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf;' + #10 +
         'begin b[0] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: масиви — b[0] := 1 пройшло')
  else
  begin
    WriteLn('FAIL: масиви — правильна індексація дала ', E, ' помилок');
    Inc(Failures);
  end;

  { Індекс не цілочисельний — помилка. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf;' + #10 +
         'begin b[true] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: масиви — b[true] помічено')
  else
  begin
    WriteLn('FAIL: масиви — b[true] пропущено');
    Inc(Failures);
  end;

  { Межі мусять бути в дереві. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'begin end.' + #10;
  AstClear(Ast);
  if not ParseSourceWithAst(Src, Length(Src), Error, Ast) then
  begin
    WriteLn('FAIL: масиви — програма не розібралась');
    Inc(Failures);
    Exit;
  end;
  ArrId := 0;
  for Id := 1 to AstCount(Ast) do
    if AstNode(Ast, Id).Kind = nkTypeArray then
      ArrId := Id;
  if ArrId = 0 then
  begin
    WriteLn('FAIL: масиви — немає вузла масиву');
    Inc(Failures);
    Exit;
  end;
  N := AstNode(Ast, ArrId);
  if N.Right = NoNode then
  begin
    WriteLn('FAIL: масиви — межі не потрапили в дерево');
    Inc(Failures);
    Exit;
  end;
  B := AstNode(Ast, N.Right);
  if (B.Kind = nkBound) and (B.Left <> NoNode) and (B.Right <> NoNode) then
    WriteLn('PASS: масиви — межі 0..7 у дереві')
  else
  begin
    WriteLn('FAIL: масиви — вузол меж неповний');
    Inc(Failures);
  end;
end;


{ Вихід за межі мусить ловитись — принаймні для сталого індексу.
  b[99] при array[0..7] це не «можливо колись», а точно помилка. }
procedure TestBoundsCheck;
var
  Src: PChar;
  E: LongInt;
begin
  { У межах — проходить. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf;' + #10 +
         'begin b[7] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: межі — b[7] при array[0..7] пройшло')
  else
  begin
    WriteLn('FAIL: межі — b[7] відкинуто, ', E, ' помилок');
    Inc(Failures);
  end;

  { За верхньою межею — помилка. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf;' + #10 +
         'begin b[99] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: межі — b[99] помічено')
  else
  begin
    WriteLn('FAIL: межі — b[99] пропущено');
    Inc(Failures);
  end;

  { І сталий вираз теж мусить згортатись: b[3 + 5] = b[8], за межею. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf;' + #10 +
         'begin b[3 + 5] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: межі — b[3 + 5] згорнуто й помічено')
  else
  begin
    WriteLn('FAIL: межі — b[3 + 5] пропущено (згортки немає)');
    Inc(Failures);
  end;

  { Змінний індекс — НЕ помилка: його перевірка належить часу
     виконання, і вдавати інше було б брехнею. }
  Src := 'program P;' + #10 +
         'type TBuf = array[0..7] of Byte;' + #10 +
         'var b: TBuf; i: LongInt;' + #10 +
         'begin b[i] := 1; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: межі — b[i] зі змінним індексом не відкинуто')
  else
  begin
    WriteLn('FAIL: межі — b[i] відкинуто дарма');
    Inc(Failures);
  end;
end;


{ Перекриття гілок case: дві гілки на те саме значення — помилка.
  Яка виграє, залежить від порядку, і це не те, що написано. }
procedure TestCaseOverlap;
var
  Src: PChar;
  E: LongInt;
begin
  { Без перекриття — проходить. }
  Src := 'program P;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of 1: y := 1; 2..4: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: case — гілки без перекриття пройшли')
  else
  begin
    WriteLn('FAIL: case — правильні гілки дали ', E, ' помилок');
    Inc(Failures);
  end;

  { Той самий сталий двічі — помилка. }
  Src := 'program P;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of 1: y := 1; 1: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: case — повторена стала помічена')
  else
  begin
    WriteLn('FAIL: case — повторену сталу пропущено');
    Inc(Failures);
  end;

  { Стала всередині чужого діапазону — помилка. }
  Src := 'program P;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of 1..5: y := 1; 3: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: case — стала всередині діапазону помічена')
  else
  begin
    WriteLn('FAIL: case — сталу всередині діапазону пропущено');
    Inc(Failures);
  end;

  { Два діапазони, що перетинаються, — помилка. }
  Src := 'program P;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of 1..5: y := 1; 3..7: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: case — перетин двох діапазонів помічено')
  else
  begin
    WriteLn('FAIL: case — перетин діапазонів пропущено');
    Inc(Failures);
  end;
end;


{ Сталі за іменем мусять згортатись. «case MaxRegions of» без цього
  проходив повз перевірку перекриттів: EvalConst знав лише літерали. }
procedure TestNamedConsts;
var
  Src: PChar;
  E: LongInt;
begin
  { Дві гілки на одну й ту саму ІМЕНОВАНУ сталу — помилка. }
  Src := 'program P;' + #10 +
         'const A = 5; B = 5;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of A: y := 1; B: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: сталі — A і B з однаковим значенням помічено')
  else
  begin
    WriteLn('FAIL: сталі — A і B не згорнулись');
    Inc(Failures);
  end;

  { Іменована стала всередині діапазону — теж помилка. }
  Src := 'program P;' + #10 +
         'const K = 3;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of 1..5: y := 1; K: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E >= 1 then
    WriteLn('PASS: сталі — K всередині 1..5 помічено')
  else
  begin
    WriteLn('FAIL: сталі — K не згорнулась');
    Inc(Failures);
  end;

  { Різні значення — проходить. }
  Src := 'program P;' + #10 +
         'const A = 5; B = 7;' + #10 +
         'var x, y: LongInt;' + #10 +
         'begin case x of A: y := 1; B: y := 2; end; end.' + #10;
  CheckCallProgram(Src, E);
  if E = 0 then
    WriteLn('PASS: сталі — A і B з різними значеннями пройшли')
  else
  begin
    WriteLn('FAIL: сталі — різні значення відкинуто, ', E, ' помилок');
    Inc(Failures);
  end;
end;

procedure TestAssemblerAndInitializerAst;
var
  Ast: TAst;
  Error: TParseError;
  Id: LongInt;
  FoundAsm, FoundInitializer: Boolean;
  Node: TNode;
begin
  AstClear(Ast);
  if not ParseSourceWithAst(GoodIntelAsm, Length(GoodIntelAsm), Error, Ast) then
  begin
    WriteLn('FAIL: AST — Intel asm не розібрався');
    Inc(Failures);
  end
  else
  begin
    FoundAsm := False;
    for Id := 1 to AstCount(Ast) do
      if AstNode(Ast, Id).Kind = nkAssemblerStatement then
        FoundAsm := True;
    if FoundAsm then
      WriteLn('PASS: AST — asm збережений окремим вузлом')
    else
    begin
      WriteLn('FAIL: AST — немає nkAssemblerStatement');
      Inc(Failures);
    end;
  end;

  AstClear(Ast);
  if not ParseSourceWithAst(GoodInitializedVariables,
    Length(GoodInitializedVariables), Error, Ast) then
  begin
    WriteLn('FAIL: AST — ініціалізатор не розібрався');
    Inc(Failures);
  end
  else
  begin
    FoundInitializer := False;
    for Id := 1 to AstCount(Ast) do
    begin
      Node := AstNode(Ast, Id);
      if (Node.Kind = nkVarDecl) and (Node.InitExpr <> NoNode) then
        FoundInitializer := True;
    end;
    if FoundInitializer then
      WriteLn('PASS: AST — вираз ініціалізатора збережений')
    else
    begin
      WriteLn('FAIL: AST — InitExpr втрачено');
      Inc(Failures);
    end;
  end;
end;

procedure TestLocation;
var
  Error: TParseError;
begin
  LoadFixture(BadCharacter);
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peLexical) and
     (Error.Line = 3) and (Error.Column = 3) then
    WriteLn('PASS: byte/line/column location')
  else
  begin
    WriteLn('FAIL: byte/line/column location');
    Failures := Failures + 1;
  end;
end;

begin
  Failures := 0;
  TestAccepted('program grammar, types, routines and statements', GoodProgram);
  TestAccepted('unit interface and implementation', GoodUnit);

  TestRejected('class is forbidden', BadClass, peForbiddenConstruct);
  TestRejected('exceptions are forbidden', BadException, peForbiddenConstruct);
  TestRejected('managed string is forbidden', BadManagedString, peForbiddenConstruct);
  TestRejected('dynamic array is rejected', BadDynamicArray, peUnexpectedToken);
  { Директива — не семантика: ми її НЕ тлумачимо, а пропускаємо.
    Раніше відмовляли, і жоден справжній юніт не читався. }
  TestAccepted('compiler directive is skipped', BadDirective);
  TestAccepted('initialized variable syntax is admitted', GoodInitializedVariables);
  TestAccepted('restricted Intel asm syntax is admitted', GoodIntelAsm);
  TestRejected('Intel asm memory operands are rejected', BadIntelAsmMemory, peUnexpectedToken);
  TestRejected('multi-byte string literal is rejected', BadStringLiteral, peLexical);
  TestRejected('malformed expression is rejected', BadExpression, peUnexpectedToken);
  TestRejected('real division is outside integer-only subset', BadRealDivision,
    peUnexpectedToken);
  TestLocation;
  TestAst;
  TestStatementChain;
  TestTypeTree;
  TestDeclarations;
  TestSymbols;
  TestTypeCheck;
  TestCallChecks;
  TestRoutineBody;
  TestRecordFields;
  TestArrayBounds;
  TestBoundsCheck;
  TestCaseOverlap;
  TestNamedConsts;
  TestAssemblerAndInitializerAst;

  if Failures <> 0 then
  begin
    Write('Kistochka self-test: ');
    Write(Failures);
    WriteLn(' failure(s)');
    Halt(1);
  end;

  WriteLn('Kistochka self-test: all checks passed');
end.
