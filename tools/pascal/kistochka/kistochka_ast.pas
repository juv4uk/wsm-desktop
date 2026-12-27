{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: компактна фіксована арена AST.

  Вузол посилається на вихідний текст через напіввідкритий span [Start, End).
  Текст не копіюється, рядки й динамічна пам'ять не потрібні.

  Дерево - це first-child / next-sibling. Parent зберігається явно,
  щоб перевіряти єдиного власника вузла та відкидати цикли.
}
unit kistochka_ast;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

const
  { 27.12.2026: 65536 -> 66560 -> 67584 -> 68608 -> 70656. kistochka_codegen.pas
    (найбільший модуль) упирається в межу після кожного розширення
    (SetCodePage, COW, запис-параметр за значенням, Str, Delete):
    +1024 вузли це 32 арени * 1024 * 48 Б ~ 1.5 МБ сталої пам'яті.
    27.12.2026 (пізніше): 70656 -> 81920. Тепер стіна - не Кісточка, а
    ui/src/vy_ornament.pas (найбільший модуль Вишні, 1600+ рядків):
    на 70656 він падав на 1515, на 72704 - на 1557, на 81920 розбирається.
    +11264 вузли це 32 арени * 11264 * 48 Б ~ 17 МБ сталої пам'яті (.bss). }
  KISTOCHKA_AST_MAX_NODES = 81920;
  KISTOCHKA_AST_NO_NODE = -1;
  { Модифікатори підпрограми (біти у Value вузла akRoutineDeclaration). }
  KISTOCHKA_ROUTINE_CDECL = 1;
  KISTOCHKA_ROUTINE_STDCALL = 2;
  KISTOCHKA_ROUTINE_INLINE = 4;
  KISTOCHKA_ROUTINE_FORWARD = 32;     { forward; тіло далі в цьому ж модулі }
  KISTOCHKA_ROUTINE_EXTERNAL = 16;    { external name '...': тіла нема }
  KISTOCHKA_ROUTINE_EXPORT = 8;       { public/export name '...': символ для лінкера }
  KISTOCHKA_ROUTINE_PUBLIC_NAME = 64; { public name '...': явне ELF-ім'я }
  KISTOCHKA_ROUTINE_ALIAS = 128;      { [public, alias: '...']: друге ім'я символа }
  { ms_abi_default / ms_abi_cdecl: конвенція Microsoft x64. Парсер приймає й
    позначає, кодогенератор відмовляє (ABI ще не реалізовано). }
  KISTOCHKA_ROUTINE_MS_ABI = 256;
  { Value вузла akCompoundStatement у модулі: яка це секція. }
  KISTOCHKA_SECTION_INITIALIZATION = 1;
  KISTOCHKA_SECTION_FINALIZATION = 2;
  { Value вузла akParameter: параметр без типу (var X, const X, out X). }
  KISTOCHKA_PARAM_UNTYPED = 1;
  { Value вузла akVariableDeclaration: змінна з export/public name. }
  KISTOCHKA_VAR_EXPORT = 1;
  { Value вузла akArrayType: відкритий масив `array of T`. }
  KISTOCHKA_ARRAY_OPEN = 1;
  { Value вузла akArrayType: єдиний тип-індекс `array[TEnum] of T`.
    Межі виміру беруться з діапазону значень переліку. }
  KISTOCHKA_ARRAY_INDEX_TYPE = 2;
  KISTOCHKA_AST_NO_RESOLVED_SYMBOL = -1;

type
  TAstNodeId = LongInt;

  TAstNodeKind = (
    akProgram,
    akUnit,
    akBlock,
    akConstSection,
    akTypeSection,
    akVarSection,
    akConstDeclaration,
    akTypeDeclaration,
    akVariableDeclaration,
    akRoutineDeclaration,
    akParameter,
    akNamedType,
    akPointerType,
    akProceduralType,
    akArrayType,
    akRecordType,
    akEnumerationType,
    akIdentifier,
    akIntegerLiteral,
    akCharacterLiteral,
    akStringLiteral,
    akBooleanLiteral,
    akNilLiteral,
    akExpression,
    akUnaryExpression,
    akBinaryExpression,
    akCallExpression,
    akFieldExpression,
    akIndexExpression,
    akDereferenceExpression,
    akAssignment,
    akCompoundStatement,
    akIfStatement,
    akWhileStatement,
    akForStatement,
    akRepeatStatement,
    akCaseStatement,
    akCaseArm,
    akEmptyStatement,
    akAssemblerStatement,
    akSetType,
    akSetLiteral,
    { try ... finally ... end: тіло й блок "нарешті" - по два нащадки-блоки. }
    akTryFinallyStatement,
    akBreakStatement,
    akContinueStatement,
    { `property Name: Type read Field;` у записі. Нащадки: ім'я властивості
      (akIdentifier), тип, ім'я поля-основи (akIdentifier). }
    akPropertyDeclaration,
    { Дійсний літерал: 0.3, 1.5, 1.6e-3, 1E9. Діапазон тексту - як у
      akIntegerLiteral, значення в Value не зберігається: Double Кісточка
      ще не знає, тож кодогенератор відмовляє ceUnsupported. }
    akRealLiteral
  );

  TAstError = (
    aeNone,
    aeBadSourceLength,
    aeInvalidSpan,
    aeCapacityExceeded,
    aeInvalidNode,
    aeAlreadyAttached,
    aeCycle,
    aeCorruptTree
  );

  { Поля впорядковані за вирівнюванням: спершу QWord, далі LongInt, потім
    два Word у кінці. Так запис займає 48 байтів замість 56 (16 арен по
    65536 вузлів - це 50 МіБ замість 56). Імена й сенс полів ті самі. }
  TAstNode = record
    Value: QWord;
    StartOffset: LongInt;
    EndOffset: LongInt;
    Parent: TAstNodeId;
    FirstChild: TAstNodeId;
    LastChild: TAstNodeId;
    NextSibling: TAstNodeId;
    { Semantic binding for identifier leaves; -1 = unresolved, -2 = intrinsic. }
    ResolvedSymbolId: LongInt;
    { Source span of the string literal in `public name '...'`, or -1/0. }
    ExportNameOffset: LongInt;
    Kind: TAstNodeKind;
    OperatorCode: Word;      { код оператора-токена; менший за 65536 }
    ExportNameLength: Word;
  end;

  PAstArena = ^TAstArena;
  TAstArena = record
    Nodes: array[0..KISTOCHKA_AST_MAX_NODES - 1] of TAstNode;
    Count: LongInt;
    SourceLength: LongInt;
    Error: TAstError;
  end;

procedure AstInit(var Arena: TAstArena; SourceLength: LongInt);

function AstNewNode(var Arena: TAstArena; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;

function AstAppendChild(var Arena: TAstArena; ParentId,
  ChildId: TAstNodeId): Boolean;

function AstValidate(const Arena: TAstArena): Boolean;

implementation

type
  PAstNode = ^TAstNode;

function IsValidNodeId(const Arena: TAstArena; NodeId: TAstNodeId): Boolean; inline;
begin
  IsValidNodeId := (NodeId >= 0) and (NodeId < Arena.Count);
end;

procedure SetAstError(var Arena: TAstArena; Error: TAstError);
begin
  if Arena.Error = aeNone then
    Arena.Error := Error;
end;

procedure AstInit(var Arena: TAstArena; SourceLength: LongInt);
begin
  { Вузли наперед не обнуляються. AstNewNode записує всі поля вузла до того,
    як зросте Count, а назовні видно лише id менші за Count: це перевіряють
    IsValidNodeId, AstAppendChild і AstValidate. Тому обнулення всіх
    KISTOCHKA_AST_MAX_NODES вузлів було сталою роботою на кожен файл, що не
    залежала від його розміру. Kind тут не обнулявся й раніше, тож
    "порожній вузол" ніколи не був контрактом цього модуля. }
  Arena.Count := 0;
  Arena.SourceLength := SourceLength;
  Arena.Error := aeNone;

  if SourceLength < 0 then
    SetAstError(Arena, aeBadSourceLength);
end;

function AstNewNode(var Arena: TAstArena; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;
var
  NodeId: TAstNodeId;
  Node: PAstNode;
begin
  AstNewNode := KISTOCHKA_AST_NO_NODE;
  if Arena.Error <> aeNone then
    Exit;

  if (StartOffset < 0) or (EndOffset < StartOffset) or
     (EndOffset > Arena.SourceLength) then
  begin
    SetAstError(Arena, aeInvalidSpan);
    Exit;
  end;

  if Arena.Count >= KISTOCHKA_AST_MAX_NODES then
  begin
    SetAstError(Arena, aeCapacityExceeded);
    Exit;
  end;

  NodeId := Arena.Count;
  { NodeId < KISTOCHKA_AST_MAX_NODES вже перевірено вище, тож адресу вузла
    беремо один раз, а поля пишемо через нього. }
  Node := @Arena.Nodes[NodeId];
  Node^.Kind := Kind;
  Node^.StartOffset := StartOffset;
  Node^.EndOffset := EndOffset;
  Node^.Parent := KISTOCHKA_AST_NO_NODE;
  Node^.FirstChild := KISTOCHKA_AST_NO_NODE;
  Node^.LastChild := KISTOCHKA_AST_NO_NODE;
  Node^.NextSibling := KISTOCHKA_AST_NO_NODE;
  Node^.Value := Value;
  Node^.OperatorCode := Word(OperatorCode);
  Node^.ResolvedSymbolId := KISTOCHKA_AST_NO_RESOLVED_SYMBOL;
  Node^.ExportNameOffset := -1;
  Node^.ExportNameLength := 0;

  Arena.Count := Arena.Count + 1;
  AstNewNode := NodeId;
end;

function AstAppendChild(var Arena: TAstArena; ParentId,
  ChildId: TAstNodeId): Boolean;
var
  Ancestor, Steps, LastId: TAstNodeId;
  ParentNode, ChildNode, LastNode: PAstNode;
begin
  AstAppendChild := False;
  if Arena.Error <> aeNone then
    Exit;

  { IsValidNodeId - це рівно (NodeId >= 0) and (NodeId < Arena.Count), тож
    заперечення двох її викликів за Де Морганом дає ті самі чотири
    порівняння. Але FPC 3.2.2 на inline-функцію, що повертає Boolean,
    матеріалізує результат у регістр (setcc + test) на кожен виклик, і в
    згенерованому коді ця пара коштувала близько 20 інструкцій із
    розгалуженнями; прямі порівняння нижче - близько 8, з тими самими
    умовами й у тому самому порядку. Це гарячий шлях: AstAppendChild
    кличеться на кожен вузол AST (понад тисячу на файл корпусу). Той
    самий код помилки aeInvalidNode і той самий вихід; жодних побічних
    ефектів у IsValidNodeId немає. }
  if (ParentId < 0) or (ParentId >= Arena.Count) or
     (ChildId < 0) or (ChildId >= Arena.Count) then
  begin
    SetAstError(Arena, aeInvalidNode);
    Exit;
  end;

  if ParentId = ChildId then
  begin
    SetAstError(Arena, aeCycle);
    Exit;
  end;

  { FPC 3.2.2 рахує imul $0x30 і додає базу на кожне звертання
    Arena.Nodes[X].Поле, а ці самі два-три вузли читаються нижче по кілька
    разів: у згенерованому asm на один виклик припадало одинадцять таких
    множень адреси. Покажчик тут нічого не міняє в поведінці - це та сама
    адреса елемента масиву, лише порахована один раз, після того як
    IsValidNodeId уже підтвердив обидва id. Ні порядок читань, ні набір
    перевірок не змінилися. }
  ParentNode := @Arena.Nodes[ParentId];
  ChildNode := @Arena.Nodes[ChildId];

  if (ChildNode^.Parent <> KISTOCHKA_AST_NO_NODE) or
     (ChildNode^.NextSibling <> KISTOCHKA_AST_NO_NODE) then
  begin
    SetAstError(Arena, aeAlreadyAttached);
    Exit;
  end;

  { A child cannot be one of its parent's ancestors. }
  { Обхід ланцюжка батьків потрібен лише тоді, коли в дитини вже є діти.
    Предком можна стати тільки через AstAppendChild, а він же й виставляє
    FirstChild, тож вузол без дітей предком бути не може, і для дерева,
    збудованого через цей самий API, результат обходу завжди «не предок».
    На розборі корпусу ChildId завжди свіжий (AstNewNode), тому обхід
    пропускається цілком: раніше на кожен вузол читалася арена 3 МБ
    навмання вгору ланцюжком, і це коштувало близько 0,2 мс на корпусі. }
  if ChildNode^.FirstChild <> KISTOCHKA_AST_NO_NODE then
  begin
    Ancestor := ParentId;
    Steps := 0;
    while Ancestor <> KISTOCHKA_AST_NO_NODE do
    begin
      if not IsValidNodeId(Arena, Ancestor) or (Steps >= Arena.Count) then
      begin
        SetAstError(Arena, aeCorruptTree);
        Exit;
      end;
      if Ancestor = ChildId then
      begin
        SetAstError(Arena, aeCycle);
        Exit;
      end;
      Ancestor := Arena.Nodes[Ancestor].Parent;
      Steps := Steps + 1;
    end;
  end;

  if ParentNode^.FirstChild = KISTOCHKA_AST_NO_NODE then
  begin
    if ParentNode^.LastChild <> KISTOCHKA_AST_NO_NODE then
    begin
      SetAstError(Arena, aeCorruptTree);
      Exit;
    end;
    ParentNode^.FirstChild := ChildId;
  end
  else
  begin
    LastId := ParentNode^.LastChild;
    { Перевірку id винесено окремим if, щоб адреса вузла рахувалася лише
      після неї: раніше це робила коротка схема or. Той самий код помилки,
      той самий порядок перевірок. }
    if not IsValidNodeId(Arena, LastId) then
    begin
      SetAstError(Arena, aeCorruptTree);
      Exit;
    end;
    LastNode := @Arena.Nodes[LastId];
    if (LastNode^.Parent <> ParentId) or
       (LastNode^.NextSibling <> KISTOCHKA_AST_NO_NODE) then
    begin
      SetAstError(Arena, aeCorruptTree);
      Exit;
    end;
    LastNode^.NextSibling := ChildId;
  end;

  ParentNode^.LastChild := ChildId;
  ChildNode^.Parent := ParentId;
  AstAppendChild := True;
end;

function AstValidate(const Arena: TAstArena): Boolean;
var
  ParentId, ChildId, LastSeen, Steps, I, Ancestor: LongInt;
  SeenCount, NonRootCount: LongInt;
  NodeCount, SourceLen: LongInt;
  Node, ChildNode: PAstNode;
  SeenChildren: array[0..KISTOCHKA_AST_MAX_NODES - 1] of Boolean;
  ParentState: array[0..KISTOCHKA_AST_MAX_NODES - 1] of Byte;
begin
  AstValidate := False;
  if (Arena.Error <> aeNone) or
     (Arena.Count < 0) or
     (Arena.Count > KISTOCHKA_AST_MAX_NODES) or
     (Arena.SourceLength < 0) then
    Exit;

  { Arena - const-параметр, тобто покажчик, і ніщо нижче в неї не пише,
    тож Arena.Count і Arena.SourceLength упродовж усього виклику ті самі.
    Доти FPC перечитував їх з запису на кожному вузлі (SourceLength -
    у перевірці межі, Count - у порівнянні Steps) і на кожному ребрі
    дитини (IsValidNodeId і Steps >= Count), щоразу заново
    завантажуючи ще й сам покажчик Arena зі стека. Тепер обидва числа
    беруться в локальні один раз, а IsValidNodeId у цих двох циклах
    замінено на те саме порівняння з локальним NodeCount: її тіло -
    рівно (NodeId >= 0) and (NodeId < Arena.Count). Жодна перевірка,
    її порядок і код помилки не змінилися. }
  NodeCount := Arena.Count;
  SourceLen := Arena.SourceLength;

  { Обнуляємо лише живі вузли 0..Count-1. Далі обидва масиви читаються
    тільки для індексів, які пройшли IsValidNodeId (тобто < Count), тож
    хвіст 32768-елементних масивів не потрібен - а коштував він
    65 536 записів на кожен виклик незалежно від розміру дерева.
    Сам обхід замінено на FillChar: False для Boolean і 0 для Byte - це
    нульовий байт, тож заповнення дає ті самі байти, що й поштучні
    присвоєння в циклі, і рівно для Count елементів. Цикл перераховував
    адресу двох масивів на кожну ітерацію; FillChar робить те саме
    блоками. Поведінка та сама: той самий діапазон, ті самі значення. }
  FillChar(SeenChildren, NodeCount, 0);
  FillChar(ParentState, NodeCount, 0);
  SeenCount := 0;
  NonRootCount := 0;

  { Адресу вузла беремо один раз на ітерацію. FPC 3.2.2 рахує
    imul $0x30 і додає базу на кожне звертання Arena.Nodes[I].Поле, а цей
    цикл читає те саме поле по кілька разів: у згенерованому asm усієї
    функції було 15 таких множень, після правки лишилося 6 (решта - у
    циклі обходу ланцюжка дітей, де адреса справді випадкова), зате
    додалися два call на FillChar. Покажчик нічого не міняє в поведінці:
    це та сама адреса елемента масиву, порахована один раз, і I вже в
    межах 0..Count-1 (перевірка вище). ParentId := I лишається: далі за
    ним іде обхід ланцюжка дітей. }
  { Покажчик вузла ведемо кроком масиву, а не перераховуємо @Arena.Nodes[I]
    щоразу: FPC 3.2.2 на кожну ітерацію рахував imul $0x38 і додавав базу
    (плюс перечитував базу зі стека). Адреси ті самі й у тому самому
    порядку: Nodes - масив без дірок, тож @Arena.Nodes[I] = @Arena.Nodes[0] + I. }
  Node := @Arena.Nodes[0];
  for I := 0 to NodeCount - 1 do
  begin
    if (Node^.StartOffset < 0) or
       (Node^.EndOffset < Node^.StartOffset) or
       (Node^.EndOffset > SourceLen) then
      Exit;

    if Node^.ExportNameOffset = -1 then
    begin
      if Node^.ExportNameLength <> 0 then
        Exit;
    end
    else if (Node^.Kind <> akRoutineDeclaration) or
            (Node^.ExportNameOffset < 0) or
            (Node^.ExportNameLength < 2) or
            (Node^.ExportNameOffset > SourceLen -
              Node^.ExportNameLength) then
      Exit;

    if (Node^.Parent <> KISTOCHKA_AST_NO_NODE) and
       ((Node^.Parent < 0) or (Node^.Parent >= NodeCount)) then
      Exit;

    if (Node^.FirstChild = KISTOCHKA_AST_NO_NODE) <>
       (Node^.LastChild = KISTOCHKA_AST_NO_NODE) then
      Exit;

    { Корінь не може мати NextSibling; не-корінь мусить бути чиїмось
      нащадком. Замість другого проходу по всіх вузлах рахуємо, скільки
      вузлів позначено як діти, і порівнюємо з кількістю не-коренів у кінці:
      дубль ловить перевірка SeenChildren у циклі нижче, тож рівність
      означає «кожен не-корінь зустрічається рівно в одному child-chain». }
    if Node^.Parent = KISTOCHKA_AST_NO_NODE then
    begin
      if Node^.NextSibling <> KISTOCHKA_AST_NO_NODE then
        Exit;
    end
    else
      NonRootCount := NonRootCount + 1;

    { Обхід ланцюжка батьків (пошук циклу) не залежить від порядку вузлів,
      тож виконується в тому самому проході.
      Швидкий вихід: якщо батько вже позначений 2, його ланцюжок до кореня
      перевірено, а отже перевірено й ланцюжок I - обидва обходи нижче лише
      виставили б ParentState[I] := 1, піднялися б до батька зі станом 2,
      переконалися б, що це не цикл, і виставили б ParentState[I] := 2. Те
      саме й для кореня (батько = NO_NODE): перший обхід одразу впирається в
      NO_NODE, другий - позначає I як 2. Тож для обох випадків обходи
      пропускаємо разом із читанням Arena.Nodes[батько].Parent - випадковим
      звертанням в арену на 3 МБ. Батько зі станом 0 (вузол із більшим id,
      ніж у батька; парсер таких не будує, але арену можна скласти й так)
      іде повним шляхом нижче: він і шукає цикл, і позначає весь ланцюжок.
      Перевірка IsValidNodeId для Node^.Parent уже стоїть вище в цій самій
      ітерації, тож індексувати ParentState[Ancestor] тут безпечно.
      Поведінка та сама: множина прийнятих і відхилених арен не змінюється. }
    if ParentState[I] = 0 then
    begin
      Ancestor := Node^.Parent;
      if (Ancestor = KISTOCHKA_AST_NO_NODE) or (ParentState[Ancestor] = 2) then
        ParentState[I] := 2
      else
      begin
        Ancestor := I;
        while (Ancestor <> KISTOCHKA_AST_NO_NODE) and
              (ParentState[Ancestor] = 0) do
        begin
          ParentState[Ancestor] := 1;
          Ancestor := Arena.Nodes[Ancestor].Parent;
          { Предок може стояти далі по масиву, і його Parent ще не перевірено. }
          if (Ancestor <> KISTOCHKA_AST_NO_NODE) and
             ((Ancestor < 0) or (Ancestor >= NodeCount)) then
            Exit;
        end;

        if (Ancestor <> KISTOCHKA_AST_NO_NODE) and
           (ParentState[Ancestor] = 1) then
          Exit;

        Ancestor := I;
        while (Ancestor <> KISTOCHKA_AST_NO_NODE) and
              (ParentState[Ancestor] = 1) do
        begin
          ParentState[Ancestor] := 2;
          Ancestor := Arena.Nodes[Ancestor].Parent;
        end;
      end;
    end;

    ParentId := I;
    ChildId := Node^.FirstChild;
    LastSeen := KISTOCHKA_AST_NO_NODE;
    Steps := 0;

    while ChildId <> KISTOCHKA_AST_NO_NODE do
    begin
      if (ChildId < 0) or (ChildId >= NodeCount) then
        Exit;
      ChildNode := @Arena.Nodes[ChildId];
      if (ChildNode^.Parent <> ParentId) or
         (Steps >= NodeCount) or SeenChildren[ChildId] then
        Exit;

      SeenChildren[ChildId] := True;
      SeenCount := SeenCount + 1;
      LastSeen := ChildId;
      ChildId := ChildNode^.NextSibling;
      Steps := Steps + 1;
    end;

    if LastSeen <> Node^.LastChild then
      Exit;
    Inc(Node);
  end;

  if SeenCount <> NonRootCount then
    Exit;

  AstValidate := True;
end;

end.
