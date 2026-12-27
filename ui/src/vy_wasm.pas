{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm: рушій WebAssembly для ядра Вишні (ADR 0016, ADR 0032, етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Усі помилки це значення:
  Load і Instantiate повертають текст причини ('' = добре), виконання повертає TWasmTrap.

  Що вміє (свідомо вузько, розширюється, не ламаючись):
    * типи i32 та i64; f32/f64 у таблиці типів чи в локалях не валять
      завантаження (їх тягне FPC RTL), але тіло з float не перевіряється
      і не виконується: виклик дає wtFloat;
    * call_indirect через таблицю 0 з перевіркою підпису (wtSig при невідповідності);
    * керування: block, loop, if/else, br, br_if, br_table, return, call, unreachable;
    * змінні: local.get/set/tee, global.get/set;
    * пам'ять: i32.load/store, load8_s/u, store8, memory.size/grow, сегменти даних;
    * арифметика, порівняння, зсуви i32;
    * імпорти функцій через Resolve: що хост не видав, модуль не отримає
      (так права з картки пакета стають можливостями, див. ADR 0016).

  Межі безпеки: "паливо" на кожну інструкцію, ліміт сторінок пам'яті, глибина викликів,
  стек значень і міток фіксованого розміру, кожен доступ до пам'яті перевіряється.

  Чого v0 НЕ робить: повної валідації типів стеку за специфікацією. Структуру (збалансовані
  блоки, індекси міток, локалів, функцій, глобалів, відомі коди операцій) перевіряє Load;
  порушення типів стеку під час виконання ловить Exec (нестача чи переповнення стека це
  trap), але програма з хибною типізацією може дати нісенітний результат, не небезпеку для
  ядра: пам'ять ядра чужому коду недоступна.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm;

interface

const
  WasmPage = 65536;
  WasmStackMax = 4096;
  WasmLabelMax = 1024;
  WasmDepthMax = 200;
  { FPC RTL для wasip1 має сигнатури до 10 параметрів (типи 42 і 43 у
    зібраному wsm_partition.wasm), тому стеля 8 валила завантаження ще до
    виконання: «параметрів забагато». 16 лишає запас і не міняє решти меж. }
  WasmMaxParams = 16;
  WasmLocalsMax = 1024;
  WasmPagesCap = 256;            { стеля пам'яті програми: 16 МіБ }

type
  TWasmTrap = (wtNone, wtUnreachable, wtStack, wtDivZero, wtOverflow, wtMemory, wtFuel,
    wtDepth, wtHost, wtIndex, wtSig, wtFloat);

  TWasmFuncType = record
    NP: LongInt;
    P: array[0..WasmMaxParams - 1] of Byte;
    NR: LongInt;
    RT: Byte;                    { тип результату: $7F i32, $7E i64 }
    Float: Boolean;              { сигнатура містить f32/f64: тіло не виконується }
  end;

  TWasmImport = record
    ModName, Name: string;
    TypeIdx: LongInt;
  end;

  TWasmExport = record
    Name: string;
    Kind: Byte;                  { 0 функція, 2 пам'ять, 3 глобал }
    Idx: LongInt;
  end;

  TWasmBody = record
    Start, Stop, NLocals: LongInt;   { Start: перша інструкція; Stop: за останнім байтом }
    Float: Boolean;                  { є float-тип або float-локаль: тіло не перевіряємо }
  end;

  TWasmGlobal = record
    Mut: Boolean;
    Ty: Byte;
    Init: QWord;
  end;

  TWasmSeg = record
    Off, Pos, Len: LongInt;      { зсув у пам'яті, позиція даних у модулі, довжина }
  end;

  TWasmModule = record
    Data: AnsiString;
    Types: array of TWasmFuncType;
    Imports: array of TWasmImport;
    Funcs: array of LongInt;
    Bodies: array of TWasmBody;
    Globals: array of TWasmGlobal;
    Segs: array of TWasmSeg;
    HasTable: Boolean;
    Table: array of LongInt;     { номери функцій, -1 = порожньо }
    HasMem: Boolean;
    MemMin, MemMax: LongInt;     { MemMax = -1, якщо не задано }
    Exps: array of TWasmExport;
    StartFunc: LongInt;          { -1, якщо нема }
    JEnd, JElse: array of LongInt;
  end;

  { Повертає номер хост-функції (>= 0) або -1: модулю цей імпорт не видано. }
  TWasmResolve = function(Ctx: Pointer; const ModName, Name: string): LongInt;
  { Виклик хост-функції. Inst вказує на TWasmInst; хост бачить пам'ять через WasmMem*. }
  TWasmHostCall = function(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PQWord;
    NArgs: LongInt; var Res: QWord): TWasmTrap;

  TWasmLabel = record
    Kind: Byte;                  { 0 block, 1 loop, 2 тіло функції }
    Cont, Height, Arity: LongInt;
  end;

  TWasmInst = record
    M: TWasmModule;
    Mem: array of Byte;
    Pages, MaxPages: LongInt;
    Globals: array of QWord;
    HostOf: array of LongInt;
    Stack: array[0..WasmStackMax - 1] of QWord;
    SP: LongInt;
    Labels: array[0..WasmLabelMax - 1] of TWasmLabel;
    LP: LongInt;
    Fuel: Int64;
    Depth: LongInt;
    Ctx: Pointer;
    HostCall: TWasmHostCall;
  end;
  PWasmInst = ^TWasmInst;

{ Розбирає й перевіряє структуру модуля. '' = добре. }
function WasmLoad(const Bytes: AnsiString; var M: TWasmModule): string;
{ Створює екземпляр: резолвить імпорти, виділяє пам'ять, виконує start. '' = добре. }
function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
{ Номер експортованої функції за іменем або -1. }
function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
{ Викликає функцію; Res має сенс, якщо HasRes. Паливо задає I.Fuel до виклику. }
function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  var Res: QWord; var HasRes: Boolean): TWasmTrap;
function WasmTrapText(T: TWasmTrap): string;

{ Доступ хоста до пам'яті модуля (з перевіркою меж). }
function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; var Dest: AnsiString): Boolean;
function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;

implementation

{$POINTERMATH ON}

function WasmTrapText(T: TWasmTrap): string;
begin
  case T of
    wtNone: WasmTrapText := 'без помилок';
    wtUnreachable: WasmTrapText := 'досягнуто unreachable';
    wtStack: WasmTrapText := 'стек: нестача або переповнення';
    wtDivZero: WasmTrapText := 'ділення на нуль';
    wtOverflow: WasmTrapText := 'переповнення цілого';
    wtMemory: WasmTrapText := 'звернення поза пам''яттю';
    wtFuel: WasmTrapText := 'паливо вичерпано';
    wtDepth: WasmTrapText := 'надто глибокі виклики';
    wtHost: WasmTrapText := 'відмова хоста';
    wtIndex: WasmTrapText := 'хибний індекс';
    wtSig: WasmTrapText := 'підпис виклику не збігається';
    wtFloat: WasmTrapText := 'викликано функцію з float-типом (f32/f64)';
  end;
end;

function IntStr(V: LongInt): string;
begin
  Str(V, IntStr);
end;

{ ---------------------------------------------------------------- завантаження }

function WasmLoad(const Bytes: AnsiString; var M: TWasmModule): string;
var
  P, N: LongInt;
  Bad: string;
  NLoc: LongInt;
  IsFloat: Boolean;

  function Fail(const Why: string): Boolean;
  begin
    if Bad = '' then
      Bad := Why + ' (зсув ' + IntStr(P - 1) + ')';
    Fail := True;
  end;

  function RdByte: Byte;
  begin
    RdByte := 0;
    if P > N then
    begin
      Fail('обірваний модуль');
      Exit;
    end;
    RdByte := Byte(Bytes[P]);
    Inc(P);
  end;

  function RdU32: LongWord;
  var
    Sh: LongInt;
    B: Byte;
    Acc: QWord;
  begin
    RdU32 := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      if (Sh = 28) and ((B and $70) <> 0) then
      begin
        Fail('LEB128 u32 завеликий');
        Exit;
      end;
      Acc := Acc or (QWord(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh > 28);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 u32 задовгий');
      Exit;
    end;
    RdU32 := LongWord(Acc);
  end;

  function RdS32: LongInt;
  var
    Sh: LongInt;
    B: Byte;
    Acc: Int64;
  begin
    RdS32 := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      Acc := Acc or (Int64(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh >= 35);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 s32 задовгий');
      Exit;
    end;
    if (Sh < 64) and ((B and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    if (Acc < -2147483648) or (Acc > 2147483647) then
    begin
      Fail('LEB128 s32 поза межами');
      Exit;
    end;
    RdS32 := LongInt(Acc);
  end;

  function RdName: string;
  var
    L, K: LongWord;
  begin
    RdName := '';
    L := RdU32;
    if Bad <> '' then
      Exit;
    if (L > 256) or (LongInt(L) > N - P + 1) then
    begin
      Fail('ім''я завелике або обірване');
      Exit;
    end;
    SetLength(RdName, L);
    for K := 1 to L do
    begin
      RdName[K] := Char(Bytes[P]);
      Inc(P);
    end;
  end;

  function RdS64: Int64;
  var
    Sh: LongInt;
    B: Byte;
    Acc: QWord;
  begin
    RdS64 := 0;
    Acc := 0;
    Sh := 0;
    repeat
      B := RdByte;
      if Bad <> '' then
        Exit;
      if Sh < 64 then
        Acc := Acc or (QWord(B and $7F) shl Sh);
      Inc(Sh, 7);
    until ((B and $80) = 0) or (Sh >= 70);
    if (B and $80) <> 0 then
    begin
      Fail('LEB128 s64 задовгий');
      Exit;
    end;
    { У десятій групі i64 лишається один значущий біт; решта мусить
      бути його знаковим розширенням. Підтримуємо padded LEB, але не
      дозволяємо обрізання зайвих бітів через зсув за межу QWord. }
    if (Sh = 70) and (B <> $00) and (B <> $7F) then
    begin
      Fail('LEB128 s64 поза межами');
      Exit;
    end;
    if (Sh < 64) and ((B and $40) <> 0) then
      Acc := Acc or (High(QWord) shl Sh);
    RdS64 := Int64(Acc);
  end;

  { const-вираз: i32.const X end або i64.const X end }
  function RdInitExpr: QWord;
  var
    Op: Byte;
  begin
    RdInitExpr := 0;
    Op := RdByte;
    if Op = $41 then
      RdInitExpr := QWord(LongWord(RdS32))
    else if Op = $42 then
      RdInitExpr := QWord(RdS64)
    else if Op = $D0 then
    begin
      { ref.null <тип>: так FPC RTL для wasip1 ініціалізує глобал-референс,
        якого v0 не виконує. Значення не має сенсу, доки його не читають. }
      RdByte;
      RdInitExpr := 0;
    end
    else
    begin
      Fail('початкове значення: лише i32.const, i64.const чи ref.null');
      Exit;
    end;
    if RdByte <> $0B then
      Fail('початкове значення без end');
  end;

  { Той самий розбір, але f32/f64 не відмова: закріплений FPC RTL для
    wasip1 тягне float-процедури, яких програма не викликає. Такий код
    позначаємо IsFloat, тип лишається завантажуваним, а виклик такої
    функції дає wtFloat — рушій виконує лише i32/i64. }
  { IsFloat тут означає «тип, якого v0 не виконує»: f32/f64, v128 і референсні
    типи (funcref $70, externref $6F). Набір збігається з тим, що
    wsm_wasi_imports_check.pas уже вважає допустимим кодом типу. FPC RTL для
    wasip1 тягне externref у сигнатуру, тому така сигнатура, як і float,
    позначається прапорцем: тіло не перевіряємо, виклик дає wtFloat. }
  function ValTypeTolerant(var IsFloat: Boolean): Byte;
  var
    B: Byte;
  begin
    IsFloat := False;
    B := RdByte;
    ValTypeTolerant := B;
    if Bad <> '' then
      Exit;
    if (B = $7C) or (B = $7D) or (B = $7B) or (B = $70) or (B = $6F) then
    begin
      IsFloat := True;
      ValTypeTolerant := 0;
    end
    else if (B <> $7F) and (B <> $7E) then
    begin
      Fail('підтримуються лише i32 та i64 (код типу ' + IntStr(B) + ')');
      ValTypeTolerant := 0;
    end;
  end;

  procedure ScanBody(Idx: LongInt);
  type
    TOpen = record
      Pos, ElseAt: LongInt;
      IsIf: Boolean;
    end;
  var
    Stk: array[0..WasmLabelMax - 1] of TOpen;
    D, Op, Q, K, Cnt, Tot, NParams: LongInt;
    Body: TWasmBody;
    LAfter: LongWord;
    BT: Byte;
    FuncEnded: Boolean;
  begin
    FuncEnded := False;
    Body := M.Bodies[Idx];
    NParams := M.Types[M.Funcs[Idx]].NP;
    Tot := Length(M.Imports) + Length(M.Funcs);
    D := 0;
    P := Body.Start;
    while (P < Body.Stop) and (Bad = '') do
    begin
      Q := P;
      Op := RdByte;
      case Op of
        $00, $01, $0F, $1A, $1B: ;
        $02, $03, $04:
          begin
            BT := RdByte;
            if (BT <> $40) and (BT <> $7F) and (BT <> $7E) then
            begin
              Fail('тип блока: лише порожній, i32 чи i64');
              Break;
            end;
            if D >= WasmLabelMax then
            begin
              Fail('вкладеність блоків завелика');
              Break;
            end;
            Stk[D].Pos := Q;
            Stk[D].ElseAt := -1;
            Stk[D].IsIf := Op = $04;
            Inc(D);
          end;
        $05:
          begin
            if (D = 0) or (not Stk[D - 1].IsIf) or (Stk[D - 1].ElseAt >= 0) then
            begin
              Fail('else без if');
              Break;
            end;
            Stk[D - 1].ElseAt := Q;
            M.JElse[Stk[D - 1].Pos] := Q;
          end;
        $0B:
          begin
            if D = 0 then
            begin
              if P <> Body.Stop then
                Fail('код після кінця функції');
              FuncEnded := True;
              Break;
            end;
            Dec(D);
            M.JEnd[Stk[D].Pos] := Q;
            if Stk[D].ElseAt >= 0 then
              M.JEnd[Stk[D].ElseAt] := Q;
          end;
        $0C, $0D:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) > D) then
              Fail('br: мітка поза вкладеністю');
          end;
        $0E:
          begin
            Cnt := LongInt(RdU32);
            if (Bad = '') and ((Cnt < 0) or (Cnt > 1024)) then
              Fail('br_table завеликий');
            K := 0;
            while (Bad = '') and (K <= Cnt) do
            begin
              LAfter := RdU32;
              if (Bad = '') and (LongInt(LAfter) > D) then
                Fail('br_table: мітка поза вкладеністю');
              Inc(K);
            end;
          end;
        $10:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Tot) then
              Fail('call: функції нема');
          end;
        $20, $21, $22:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= NParams + Body.NLocals) then
              Fail('локальної змінної нема');
          end;
        $23, $24:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Length(M.Globals)) then
              Fail('глобала нема');
          end;
        $11:
          begin
            LAfter := RdU32;
            if (Bad = '') and (LongInt(LAfter) >= Length(M.Types)) then
              Fail('call_indirect: типу нема');
            if (Bad = '') and (RdByte <> 0) then
              Fail('call_indirect: лише таблиця 0');
            if (Bad = '') and not M.HasTable then
              Fail('call_indirect без таблиці');
          end;
        $28, $29, $2C..$35, $36, $37, $3A..$3E:
          begin
            RdU32;
            RdU32;
            if (Bad = '') and not M.HasMem then
              Fail('доступ до пам''яті без пам''яті');
          end;
        $2A, $2B, $38, $39:
          begin
            { f32/f64 load і store: такі самі memarg, але тіло вже
              float-ове - виконувати його v0 не буде. }
            RdU32;
            RdU32;
            if (Bad = '') and not M.HasMem then
              Fail('доступ до пам''яті без пам''яті');
            M.Bodies[Idx].Float := True;
          end;
        $43:
          begin
            { f32.const: чотири байти little-endian, не LEB128. }
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            M.Bodies[Idx].Float := True;
          end;
        $44:
          begin
            { f64.const: вісім байтів little-endian. }
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            RdByte;
            M.Bodies[Idx].Float := True;
          end;
        { f32/f64: порівняння ($5B..$66), арифметика ($8B..$A6) і
          конверсії ($A8..$AB, $AE..$BF). Саме ці діапазони, а не весь
          $A7..$C4: у ньому є цілочисельні конверсії, які рушій виконує -
          i32.wrap_i64 ($A7), i64.extend_i32_s/u ($AC/$AD) і
          i32/i64.extend8/16/32_s ($C0..$C4). Раніше вони теж позначали
          тіло float-овим, і виклик давав wtFloat замість результату -
          саме тому падали i32.wrap_i64 та i64.extend_i32_s. }
        $5B..$66, $8B..$A6, $A8..$AB, $AE..$BF:
          M.Bodies[Idx].Float := True;
        $A7, $AC, $AD, $C0..$C4: ;
        $3F, $40:
          begin
            if RdByte <> 0 then
              Fail('зарезервований байт memory.size/grow');
            if (Bad = '') and not M.HasMem then
              Fail('memory.* без пам''яті');
          end;
        $41: RdS32;
        $42: RdS64;
        $45..$5A, $67..$8A: ;
        $FC:
          begin
            { bulk memory: RTL для wasip1 збирає memcpy/memset у memory.copy
              і memory.fill. Формат: u32 під-код, далі іміденти за під-кодом.
              trunc_sat (0..7) — float-перетворення, тож тіло позначаємо
              float, як і на f32/f64.const: рушій його не виконує. }
            K := LongInt(RdU32);
            case K of
              $08: begin RdU32; RdU32; end;   { memory.init data, mem }
              $09: RdU32;                     { data.drop }
              $0A: begin RdU32; RdU32; end;   { memory.copy dst, src }
              $0B: RdU32;                     { memory.fill mem }
            else
              begin
                Body.Float := True;
                M.Bodies[Idx].Float := True;
                Break;
              end;
            end;
          end;
      else
        Fail('непідтримувана операція 0x' + IntStr(Op));
      end;
    end;
    if (Bad = '') and (not Body.Float) and (D <> 0) then
      Fail('незакритий блок у тілі функції');
    if (Bad = '') and (not Body.Float) and (Body.Stop <= Body.Start) then
      Fail('порожнє тіло функції');
    if (Bad = '') and (not Body.Float) and (not FuncEnded) then
      Fail('тіло функції без end');
  end;

var
  SecId: Byte;
  SecEnd, K, J, Cnt, Count, T0: LongInt;
  Sz: LongWord;
  Kind: Byte;
  Fl: LongWord;
  Seen: set of Byte;
begin
  WasmLoad := '';
  Bad := '';
  N := Length(Bytes);
  P := 1;
  M.Data := Bytes;
  SetLength(M.Types, 0);
  SetLength(M.Imports, 0);
  SetLength(M.Funcs, 0);
  SetLength(M.Bodies, 0);
  SetLength(M.Globals, 0);
  SetLength(M.Segs, 0);
  SetLength(M.Exps, 0);
  M.HasMem := False;
  M.HasTable := False;
  SetLength(M.Table, 0);
  M.MemMin := 0;
  M.MemMax := -1;
  M.StartFunc := -1;
  SetLength(M.JEnd, N + 2);
  SetLength(M.JElse, N + 2);
  for K := 0 to N + 1 do
  begin
    M.JEnd[K] := -1;
    M.JElse[K] := -1;
  end;
  if (N < 8) or (Copy(Bytes, 1, 8) <> #0'asm'#1#0#0#0) then
  begin
    WasmLoad := 'не модуль WebAssembly 1.0 (магія чи версія)';
    Exit;
  end;
  P := 9;
  Seen := [];
  while (P <= N) and (Bad = '') do
  begin
    SecId := RdByte;
    Sz := RdU32;
    if Bad <> '' then
      Break;
    { Sz має тип u32; перевіряємо межу без знакового звуження. }
    if QWord(Sz) > QWord(N - P + 1) then
    begin
      Fail('секція виходить за межі модуля');
      Break;
    end;
    SecEnd := P + LongInt(Sz);
    if SecId <> 0 then
    begin
      if SecId in Seen then
      begin
        Fail('секція повторена');
        Break;
      end;
      Include(Seen, SecId);
    end;
    case SecId of
      0: P := SecEnd;
      1:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail('типів завелика кількість');
          SetLength(M.Types, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdByte <> $60 then
            begin
              Fail('тип функції має починатись з 0x60');
              Break;
            end;
            M.Types[K].NP := LongInt(RdU32);
            if (Bad = '') and ((M.Types[K].NP < 0) or (M.Types[K].NP > WasmMaxParams)) then
              Fail('параметрів забагато');
            M.Types[K].Float := False;
            for J := 0 to M.Types[K].NP - 1 do
              if Bad = '' then
              begin
                M.Types[K].P[J] := ValTypeTolerant(IsFloat);
                if IsFloat then
                  M.Types[K].Float := True;
              end;
            M.Types[K].NR := LongInt(RdU32);
            if (Bad = '') and (M.Types[K].NR > 1) then
              Fail('v0: не більше одного результату');
            M.Types[K].RT := 0;
            for J := 0 to M.Types[K].NR - 1 do
              if Bad = '' then
              begin
                M.Types[K].RT := ValTypeTolerant(IsFloat);
                if IsFloat then
                  M.Types[K].Float := True;
              end;
          end;
        end;
      2:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 256) then
            Fail('імпортів завелика кількість');
          SetLength(M.Imports, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Imports[K].ModName := RdName;
            M.Imports[K].Name := RdName;
            Kind := RdByte;
            if (Bad = '') and (Kind <> 0) then
            begin
              Fail('v0 імпортує лише функції');
              Break;
            end;
            M.Imports[K].TypeIdx := LongInt(RdU32);
            if (Bad = '') and ((M.Imports[K].TypeIdx < 0) or (M.Imports[K].TypeIdx >= Length(M.Types))) then
              Fail('імпорт: хибний тип');
          end;
        end;
      3:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 4096) then
            Fail('функцій завелика кількість');
          SetLength(M.Funcs, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Funcs[K] := LongInt(RdU32);
            if (Bad = '') and ((M.Funcs[K] < 0) or (M.Funcs[K] >= Length(M.Types))) then
              Fail('функція: хибний тип');
          end;
        end;
      4:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> 1) then
            Fail('v0: рівно одна таблиця');
          if (Bad = '') and (RdByte <> $70) then
            Fail('таблиця: лише funcref');
          Fl := RdU32;
          T0 := LongInt(RdU32);
          if (Bad = '') and (Fl = 1) then
            RdU32
          else if (Bad = '') and (Fl <> 0) then
            Fail('межі таблиці: невідомий прапор');
          if (Bad = '') and ((T0 < 0) or (T0 > 65536)) then
            Fail('таблиця завелика');
          if Bad = '' then
          begin
            M.HasTable := True;
            SetLength(M.Table, T0);
            for K := 0 to T0 - 1 do
              M.Table[K] := -1;
          end;
        end;
      9:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail('елементів завелика кількість');
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdU32 <> 0 then
            begin
              Fail('v0: лише активні елементи таблиці 0');
              Break;
            end;
            T0 := LongInt(LongWord(RdInitExpr));
            Cnt := LongInt(RdU32);
            if (Bad = '') and (not M.HasTable or (T0 < 0) or (Cnt < 0) or (Int64(T0) + Cnt > Length(M.Table))) then
            begin
              Fail('елемент виходить за таблицю');
              Break;
            end;
            for J := 0 to Cnt - 1 do
              if Bad = '' then
                M.Table[T0 + J] := LongInt(RdU32);
          end;
        end;
      5:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> 1) then
            Fail('v0: рівно одна пам''ять');
          Fl := RdU32;
          M.MemMin := LongInt(RdU32);
          M.HasMem := True;
          if (Bad = '') and (Fl = 1) then
            M.MemMax := LongInt(RdU32)
          else if (Bad = '') and (Fl <> 0) then
            Fail('межі пам''яті: невідомий прапор');
          if (Bad = '') and ((M.MemMin < 0) or (M.MemMin > WasmPagesCap)) then
            Fail('пам''яті забагато сторінок');
        end;
      6:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 256) then
            Fail('глобалів завелика кількість');
          SetLength(M.Globals, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Globals[K].Ty := ValTypeTolerant(IsFloat);
            M.Globals[K].Mut := RdByte = 1;
            M.Globals[K].Init := RdInitExpr;
          end;
        end;
      7:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail('експортів завелика кількість');
          SetLength(M.Exps, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            M.Exps[K].Name := RdName;
            M.Exps[K].Kind := RdByte;
            M.Exps[K].Idx := LongInt(RdU32);
          end;
        end;
      8:
        begin
          M.StartFunc := LongInt(RdU32);
        end;
      10:
        begin
          Count := LongInt(RdU32);
          if (Bad = '') and (Count <> Length(M.Funcs)) then
            Fail('кодових тіл не стільки, скільки функцій');
          SetLength(M.Bodies, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            Sz := RdU32;
            if (Bad = '') and (P > SecEnd) then
            begin
              Fail('тіло функції виходить за секцію');
              Break;
            end;
            if (Bad = '') and (QWord(Sz) > QWord(SecEnd - P)) then
            begin
              Fail('тіло функції виходить за секцію');
              Break;
            end;
            T0 := P + LongInt(Sz);
            Cnt := LongInt(RdU32);
            NLoc := 0;
            M.Bodies[K].Float := False;
            for J := 1 to Cnt do
            begin
              if Bad <> '' then
                Break;
              Fl := RdU32;
              ValTypeTolerant(IsFloat);
              if IsFloat then
                M.Bodies[K].Float := True;
              NLoc := NLoc + LongInt(Fl);
              if (Bad = '') and ((NLoc < 0) or (NLoc > WasmLocalsMax)) then
                Fail('локальних змінних забагато');
            end;
            M.Bodies[K].Start := P;
            M.Bodies[K].Stop := T0;
            M.Bodies[K].NLocals := NLoc;
            if (Bad = '') and (T0 <= P) then
              Fail('порожнє тіло функції');
            P := T0;
          end;
        end;
      11:
        begin
          Count := LongInt(RdU32);
          if (Count < 0) or (Count > 1024) then
            Fail('сегментів даних завелика кількість');
          SetLength(M.Segs, Count);
          for K := 0 to Count - 1 do
          begin
            if Bad <> '' then
              Break;
            if RdU32 <> 0 then
            begin
              Fail('v0: лише активні сегменти пам''яті 0');
              Break;
            end;
            M.Segs[K].Off := LongInt(LongWord(RdInitExpr));
            M.Segs[K].Len := LongInt(RdU32);
            M.Segs[K].Pos := P;
            if (Bad = '') and ((M.Segs[K].Len < 0) or (M.Segs[K].Len > SecEnd - P) or (M.Segs[K].Off < 0)) then
              Fail('сегмент даних виходить за межі');
            P := P + M.Segs[K].Len;
          end;
        end;
    else
      Fail('невідома секція ' + IntStr(SecId));
    end;
    if (Bad = '') and (P <> SecEnd) then
      Fail('секція ' + IntStr(SecId) + ': розмір не збігається з вмістом');
  end;
  if Bad = '' then
  begin
    if Length(M.Bodies) <> Length(M.Funcs) then
      Fail('немає секції коду');
  end;
  if Bad = '' then
    for K := 0 to High(M.Bodies) do
      if Bad = '' then
      begin
        { Тіла з float-типом не перевіряємо: рушій їх не виконує, а виклик
          такого тіла дає wtFloat ще до першої інструкції. }
        if M.Types[M.Funcs[K]].Float then
          M.Bodies[K].Float := True;
        if not M.Bodies[K].Float then
          ScanBody(K);
      end;
  if (Bad = '') and (M.StartFunc >= Length(M.Imports) + Length(M.Funcs)) then
    Fail('start: функції нема');
  if Bad = '' then
    for K := 0 to High(M.Table) do
      if (M.Table[K] >= Length(M.Imports) + Length(M.Funcs)) then
        Fail('елемент таблиці: функції нема');
  if Bad = '' then
    for K := 0 to High(M.Exps) do
      if (M.Exps[K].Kind = 0) and (M.Exps[K].Idx >= Length(M.Imports) + Length(M.Funcs)) then
        Fail('експорт: функції нема');
  WasmLoad := Bad;
end;

function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
var
  K: LongInt;
begin
  WasmFindExport := -1;
  for K := 0 to High(M.Exps) do
    if (M.Exps[K].Kind = 0) and (M.Exps[K].Name = Name) then
    begin
      WasmFindExport := M.Exps[K].Idx;
      Exit;
    end;
end;

{ ---------------------------------------------------------------- пам'ять хоста }

function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; var Dest: AnsiString): Boolean;
var
  K: LongInt;
begin
  Dest := '';
  if (Addr < 0) or (Len < 0) or (Int64(Addr) + Len > Length(I.Mem)) then
  begin
    WasmMemRead := False;
    Exit;
  end;
  SetLength(Dest, Len);
  for K := 0 to Len - 1 do
    Dest[K + 1] := Char(I.Mem[Addr + K + 1]);
  WasmMemRead := True;
end;

function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: RawByteString): Boolean;
var
  K: LongInt;
begin
  if (Addr < 0) or (Int64(Addr) + Length(Src) > Length(I.Mem)) then
  begin
    WasmMemWrite := False;
    Exit;
  end;
  for K := 1 to Length(Src) do
    I.Mem[Addr + K] := Byte(Src[K]);
  WasmMemWrite := True;
end;

{ ---------------------------------------------------------------- виконання }

{ Значення на стеку 64-бітні. i32 лежить розширений нулями (старші 32 біти завжди 0). }

function SExt(V: QWord; Bits: LongInt): QWord;
begin
  if Bits >= 64 then
  begin
    SExt := V;
    Exit;
  end;
  if ((V shr (Bits - 1)) and 1) <> 0 then
    SExt := V or (High(QWord) shl Bits)
  else
    SExt := V and ((QWord(1) shl Bits) - 1);
end;

function Sar64(V: QWord; N: LongInt): QWord;
begin
  if N = 0 then
  begin
    Sar64 := V;
    Exit;
  end;
  Sar64 := V shr N;
  if V >= QWord($8000000000000000) then
    Sar64 := Sar64 or (High(QWord) shl (64 - N));
end;

function Sgn(A: QWord; Wide: Boolean): Int64;
begin
  if Wide then
    Sgn := Int64(A)
  else
    Sgn := Int64(LongInt(LongWord(A)));
end;

{ K: 0 eq, 1 ne, 2 lt_s, 3 lt_u, 4 gt_s, 5 gt_u, 6 le_s, 7 le_u, 8 ge_s, 9 ge_u }
function CmpOp(K: LongInt; A, B: QWord; Wide: Boolean): QWord;
var
  SA, SB: Int64;
  R: Boolean;
begin
  if not Wide then
  begin
    A := A and $FFFFFFFF;
    B := B and $FFFFFFFF;
  end;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  case K of
    0: R := A = B;
    1: R := A <> B;
    2: R := SA < SB;
    3: R := A < B;
    4: R := SA > SB;
    5: R := A > B;
    6: R := SA <= SB;
    7: R := A <= B;
    8: R := SA >= SB;
  else
    R := A >= B;
  end;
  if R then
    CmpOp := 1
  else
    CmpOp := 0;
end;

{ K: 0 add, 1 sub, 2 mul, 3 div_s, 4 div_u, 5 rem_s, 6 rem_u, 7 and, 8 or, 9 xor,
  10 shl, 11 shr_s, 12 shr_u, 13 rotl, 14 rotr }
function BinOp(K: LongInt; A, B: QWord; Wide: Boolean; var R: QWord): TWasmTrap;
var
  Mask: QWord;
  Bits, N: LongInt;
  SA, SB, MinS: Int64;
begin
  BinOp := wtNone;
  R := 0;
  if Wide then
  begin
    Mask := High(QWord);
    Bits := 64;
    MinS := Low(Int64);
  end
  else
  begin
    Mask := $FFFFFFFF;
    Bits := 32;
    MinS := -2147483648;
  end;
  A := A and Mask;
  B := B and Mask;
  SA := Sgn(A, Wide);
  SB := Sgn(B, Wide);
  N := LongInt(B and QWord(Bits - 1));
  case K of
    0: R := (A + B) and Mask;
    1: R := (A - B) and Mask;
    2: R := (A * B) and Mask;
    3:
      if SB = 0 then
        BinOp := wtDivZero
      else if (SA = MinS) and (SB = -1) then
        BinOp := wtOverflow
      else
        R := QWord(SA div SB) and Mask;
    4:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A div B;
    5:
      if SB = 0 then
        BinOp := wtDivZero
      else if SB = -1 then
        R := 0
      else
        R := QWord(SA mod SB) and Mask;
    6:
      if B = 0 then
        BinOp := wtDivZero
      else
        R := A mod B;
    7: R := A and B;
    8: R := A or B;
    9: R := A xor B;
    10: R := (A shl N) and Mask;
    11: R := Sar64(QWord(SA), N) and Mask;
    12: R := A shr N;
    13:
      if N = 0 then
        R := A
      else
        R := ((A shl N) or (A shr (Bits - N))) and Mask;
    14:
      if N = 0 then
        R := A
      else
        R := ((A shr N) or (A shl (Bits - N))) and Mask;
  end;
end;

{ K: 0 clz, 1 ctz, 2 popcnt }
function UnOp(K: LongInt; A: QWord; Wide: Boolean): QWord;
var
  Bits, N, C: LongInt;
begin
  if Wide then
    Bits := 64
  else
  begin
    Bits := 32;
    A := A and $FFFFFFFF;
  end;
  C := 0;
  case K of
    0:
      begin
        for N := Bits - 1 downto 0 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
    1:
      begin
        for N := 0 to Bits - 1 do
          if ((A shr N) and 1) = 0 then
            Inc(C)
          else
            Break;
      end;
  else
    for N := 0 to Bits - 1 do
      if ((A shr N) and 1) <> 0 then
        Inc(C);
  end;
  UnOp := QWord(C);
end;

function FuncTy(const M: TWasmModule; Fn: LongInt): TWasmFuncType;
begin
  if Fn < Length(M.Imports) then
    FuncTy := M.Types[M.Imports[Fn].TypeIdx]
  else
    FuncTy := M.Types[M.Funcs[Fn - Length(M.Imports)]];
end;

function SameSig(const A, B: TWasmFuncType): Boolean;
var
  K: LongInt;
begin
  SameSig := (A.NP = B.NP) and (A.NR = B.NR) and ((A.NR = 0) or (A.RT = B.RT));
  if SameSig then
    for K := 0 to A.NP - 1 do
      if A.P[K] <> B.P[K] then
      begin
        SameSig := False;
        Exit;
      end;
end;

function Exec(var I: TWasmInst; Fn: LongInt): TWasmTrap;
var
  T: TWasmTrap;
  Pc, Base, LBase, NImp, OpBase, OpPos: LongInt;
  Body: TWasmBody;
  Ty: TWasmFuncType;
  Op, BT: Byte;
  Done: Boolean;
  A, B, V64, Q: QWord;
  X: LongWord;
  Addr, K, N, Cnt, Tgt, Sz: LongInt;
  HostRes: QWord;
  { Код модуля як масив з 1-базовою адресацією (як AnsiString), без звернень до рядка. }
  Code: PByte;
  { Гарячий цикл тримає лічильник, вершину стека й паливо у локальних змінних, які
    не захоплюють вкладені процедури, тож лишаються в регістрах. Перед повільним
    шляхом їх записують у Pc, I.SP, I.Fuel і зчитують назад. }
  P, S, Tg2: LongInt;
  Fl: Int64;
  Stk: PQWord;
  Hot: Boolean;

  function Pop: QWord;
  begin
    if I.SP <= OpBase then
    begin
      T := wtStack;
      Pop := 0;
      Exit;
    end;
    Dec(I.SP);
    Pop := I.Stack[I.SP];
  end;

  procedure Push(V: QWord);
  begin
    if I.SP >= WasmStackMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Stack[I.SP] := V;
    Inc(I.SP);
  end;

  function U32: LongWord;
  var
    Sh: LongInt;
    Bt: Byte;
  begin
    Bt := Code[Pc];
    Inc(Pc);
    if Bt < $80 then
    begin
      U32 := Bt;
      Exit;
    end;
    U32 := Bt and $7F;
    Sh := 7;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      U32 := U32 or (LongWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh > 28);
  end;

  function S32: LongInt;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: Int64;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      Acc := Acc or (Int64(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 35);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    S32 := LongInt(Acc);
  end;

  function S64: QWord;
  var
    Sh: LongInt;
    Bt: Byte;
    Acc: QWord;
  begin
    Acc := 0;
    Sh := 0;
    repeat
      Bt := Code[Pc];
      Inc(Pc);
      if Sh < 64 then
        Acc := Acc or (QWord(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 70);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (High(QWord) shl Sh);
    S64 := Acc;
  end;

  procedure Finish;
  var
    R: QWord;
  begin
    R := 0;
    if Ty.NR = 1 then
    begin
      R := Pop;
      if T <> wtNone then
        Exit;
    end;
    I.SP := Base;
    if Ty.NR = 1 then
    begin
      OpBase := 0;
      Push(R);
    end;
    I.LP := LBase;
    Dec(I.Depth);
    Done := True;
  end;

  procedure Branch(Nn: LongInt);
  var
    Tg, Ar, H, Kk: LongInt;
  begin
    Tg := I.LP - 1 - Nn;
    if (Tg < LBase) or (Tg >= I.LP) then
    begin
      T := wtIndex;
      Exit;
    end;
    if Tg = LBase then
    begin
      Finish;
      Exit;
    end;
    Ar := I.Labels[Tg].Arity;
    H := I.Labels[Tg].Height;
    if I.SP - Ar < H then
    begin
      T := wtStack;
      Exit;
    end;
    for Kk := 0 to Ar - 1 do
      I.Stack[H + Kk] := I.Stack[I.SP - Ar + Kk];
    I.SP := H + Ar;
    Pc := I.Labels[Tg].Cont;
    if I.Labels[Tg].Kind = 1 then
      I.LP := Tg + 1
    else
      I.LP := Tg;
  end;

  procedure PushLabel(Kind: Byte; Cont, Arity: LongInt);
  begin
    if I.LP >= WasmLabelMax then
    begin
      T := wtStack;
      Exit;
    end;
    I.Labels[I.LP].Kind := Kind;
    I.Labels[I.LP].Cont := Cont;
    I.Labels[I.LP].Height := I.SP;
    I.Labels[I.LP].Arity := Arity;
    Inc(I.LP);
  end;

  { align+offset; для запису спершу знімає значення, далі адресу; повертає перевірену адресу }
  function MemAddr(Size: LongInt; IsStore: Boolean; var Val: QWord): LongInt;
  var
    Off: LongWord;
    Ad: Int64;
  begin
    U32;
    Off := U32;
    Val := 0;
    if IsStore then
      Val := Pop;
    Ad := Int64(Pop and $FFFFFFFF) + Int64(Off);
    if (T = wtNone) and (Ad + Size > Length(I.Mem)) then
      T := wtMemory;
    if T <> wtNone then
      MemAddr := 0
    else
      MemAddr := LongInt(Ad);
  end;

  { Найкоротший доведений leaf-виклик із виміряного ModCalls: один параметр,
    local.get 0; i32.const (однобайтовий SLEB); i32.add; end.
    Усе інше йде через повний Exec без зміни поведінки. }
  function TryExecLeafI32Add(LeafFn: LongInt): Boolean;
  var
    LeafBody: TWasmBody;
    LeafTy: TWasmFuncType;
    StackBase: LongInt;
    Immediate: Byte;
    Addend, Sum: QWord;
  begin
    TryExecLeafI32Add := False;
    if (LeafFn < NImp) or (LeafFn >= NImp + Length(I.M.Funcs)) then
      Exit;
    LeafBody := I.M.Bodies[LeafFn - NImp];
    LeafTy := I.M.Types[I.M.Funcs[LeafFn - NImp]];
    if (LeafTy.NP <> 1) or (LeafTy.P[0] <> $7F) or
      (LeafTy.NR <> 1) or (LeafTy.RT <> $7F) or LeafTy.Float or
      LeafBody.Float or (LeafBody.NLocals <> 0) or
      (LeafBody.Stop - LeafBody.Start <> 6) then
      Exit;
    if (I.Fuel <= 4) or (I.Depth >= WasmDepthMax) or
      (I.LP >= WasmLabelMax) or (I.SP < LeafTy.NP) then
      Exit;
    StackBase := I.SP - LeafTy.NP;
    if StackBase + LeafTy.NP + LeafBody.NLocals + 2 >= WasmStackMax then
      Exit;
    if (Code[LeafBody.Start] <> $20) or (Code[LeafBody.Start + 1] <> 0) or
      (Code[LeafBody.Start + 2] <> $41) or
      (Code[LeafBody.Start + 4] <> $6A) or
      (Code[LeafBody.Start + 5] <> $0B) then
      Exit;
    Immediate := Code[LeafBody.Start + 3];
    if Immediate >= $80 then
      Exit;
    if (Immediate and $40) <> 0 then
      Addend := QWord(LongInt(Immediate) - $80)
    else
      Addend := Immediate;
    Sum := (I.Stack[StackBase] and $FFFFFFFF) + Addend;
    I.Stack[StackBase] := Sum and $FFFFFFFF;
    I.SP := StackBase + 1;
    I.Fuel := I.Fuel - 4;
    TryExecLeafI32Add := True;
  end;

  function LoadN(Ad, Size: LongInt): QWord;
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: begin LoadN := I.Mem[Ad + 1]; Exit; end;
      2: begin LoadN := PWord(@I.Mem[Ad + 1])^; Exit; end;
      4: begin LoadN := PLongWord(@I.Mem[Ad + 1])^; Exit; end;
      8: begin LoadN := PQWord(@I.Mem[Ad + 1])^; Exit; end;
    end;
{$ENDIF}
    LoadN := 0;
    for Kk := Size - 1 downto 0 do
      LoadN := (LoadN shl 8) or I.Mem[Ad + Kk + 1];
  end;

  procedure StoreN(Ad, Size: LongInt; V: QWord);
  var
    Kk: LongInt;
  begin
{$IFDEF ENDIAN_LITTLE}
    case Size of
      1: begin I.Mem[Ad + 1] := Byte(V); Exit; end;
      2: begin PWord(@I.Mem[Ad + 1])^ := Word(V); Exit; end;
      4: begin PLongWord(@I.Mem[Ad + 1])^ := LongWord(V); Exit; end;
      8: begin PQWord(@I.Mem[Ad + 1])^ := V; Exit; end;
    end;
{$ENDIF}
    for Kk := 0 to Size - 1 do
    begin
      I.Mem[Ad + Kk + 1] := Byte(V);
      V := V shr 8;
    end;
  end;

  function MemSize(O: Byte): LongInt;
  begin
    case O of
      $29, $37: MemSize := 8;
      $28, $34, $35, $36, $3E: MemSize := 4;
      $2E, $2F, $32, $33, $3B, $3D: MemSize := 2;
    else
      MemSize := 1;
    end;
  end;

begin
  T := wtNone;
  Done := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
  begin
    Exec := wtIndex;
    Exit;
  end;
  if Fn < NImp then
  begin
    Ty := I.M.Types[I.M.Imports[Fn].TypeIdx];
    if Ty.Float then
    begin
      Exec := wtFloat;
      Exit;
    end;
    if I.SP < Ty.NP then
    begin
      Exec := wtStack;
      Exit;
    end;
    if not Assigned(I.HostCall) then
    begin
      Exec := wtHost;
      Exit;
    end;
    HostRes := 0;
    T := I.HostCall(I.Ctx, @I, I.HostOf[Fn], @I.Stack[I.SP - Ty.NP], Ty.NP, HostRes);
    if T <> wtNone then
    begin
      Exec := T;
      Exit;
    end;
    Dec(I.SP, Ty.NP);
    if Ty.NR = 1 then
    begin
      if I.SP >= WasmStackMax then
      begin
        Exec := wtStack;
        Exit;
      end;
      if Ty.RT = $7F then
        HostRes := HostRes and $FFFFFFFF;
      I.Stack[I.SP] := HostRes;
      Inc(I.SP);
    end;
    Exec := wtNone;
    Exit;
  end;
  Body := I.M.Bodies[Fn - NImp];
  Ty := I.M.Types[I.M.Funcs[Fn - NImp]];
  if Ty.Float or Body.Float then
  begin
    Exec := wtFloat;
    Exit;
  end;
  if I.Depth >= WasmDepthMax then
  begin
    Exec := wtDepth;
    Exit;
  end;
  if I.SP < Ty.NP then
  begin
    Exec := wtStack;
    Exit;
  end;
  Base := I.SP - Ty.NP;
  if Base + Ty.NP + Body.NLocals + 2 >= WasmStackMax then
  begin
    Exec := wtStack;
    Exit;
  end;
  for K := Ty.NP to Ty.NP + Body.NLocals - 1 do
    I.Stack[Base + K] := 0;
  I.SP := Base + Ty.NP + Body.NLocals;
  OpBase := I.SP;
  Inc(I.Depth);
  LBase := I.LP;
  PushLabel(2, Body.Stop, Ty.NR);
  if T <> wtNone then
  begin
    Exec := T;
    Exit;
  end;
  Pc := Body.Start;
  Code := PByte(Pointer(I.M.Data)) - 1;
  P := Pc;
  S := I.SP;
  Fl := I.Fuel;
  Stk := @I.Stack[0];
  while (not Done) and (T = wtNone) do
  begin
    Dec(Fl);
    if Fl <= 0 then
    begin
      I.Fuel := Fl;
      I.SP := S;
      Exec := wtFuel;
      Exit;
    end;
    Op := Code[P];
    Inc(P);
    Hot := True;
    case Op of
      $0B:
        if I.LP - 1 = LBase then
          Hot := False
        else
          Dec(I.LP);
      $02, $03:
        begin
          BT := Code[P];
          if I.LP >= WasmLabelMax then
            T := wtStack
          else
          begin
            if Op = $02 then
            begin
              I.Labels[I.LP].Kind := 0;
              I.Labels[I.LP].Cont := I.M.JEnd[P - 1] + 1;
              I.Labels[I.LP].Arity := Ord(BT <> $40);
            end
            else
            begin
              I.Labels[I.LP].Kind := 1;
              I.Labels[I.LP].Cont := P + 1;
              I.Labels[I.LP].Arity := 0;
            end;
            I.Labels[I.LP].Height := S;
            Inc(I.LP);
          end;
          Inc(P);
        end;
      $0C:
        begin
          BT := Code[P];
          Hot := False;
          if BT < $80 then
          begin
            Tg2 := I.LP - 1 - BT;
            if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
              and (S >= I.Labels[Tg2].Height) then
            begin
              Hot := True;
              S := I.Labels[Tg2].Height;
              P := I.Labels[Tg2].Cont;
              if I.Labels[Tg2].Kind = 1 then
                I.LP := Tg2 + 1
              else
                I.LP := Tg2;
            end;
          end;
        end;
      $0D:
        begin
          BT := Code[P];
          Hot := False;
          if (BT < $80) and (S > OpBase) then
          begin
            if LongWord(Stk[S - 1]) = 0 then
            begin
              Hot := True;
              Dec(S);
              Inc(P);
            end
            else
            begin
              Tg2 := I.LP - 1 - BT;
              if (Tg2 > LBase) and (Tg2 < I.LP) and (I.Labels[Tg2].Arity = 0)
                and (S - 1 >= I.Labels[Tg2].Height) then
              begin
                Hot := True;
                S := I.Labels[Tg2].Height;
                P := I.Labels[Tg2].Cont;
                if I.Labels[Tg2].Kind = 1 then
                  I.LP := Tg2 + 1
                else
                  I.LP := Tg2;
              end;
            end;
          end;
        end;
      $20, $21, $22, $23, $24:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            K := BT;
            case Op of
              $20:
                if S >= WasmStackMax then
                  T := wtStack
                else
                begin
                  Stk[S] := Stk[Base + K];
                  Inc(S);
                  { злиття двох інструкцій в одну диспетчеризацію: паливо знімається за обидві,
                    а коли його не вистачає на другу, вона виконується звичайним шляхом }
                  if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $20) and (Code[P + 1] < $80) then
                  begin
                    Stk[S] := Stk[Base + Code[P + 1]];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end
                  else if (Fl > 1) and (S < WasmStackMax) and (Code[P] = $41) and (Code[P + 1] < $40) then
                  begin
                    Stk[S] := Code[P + 1];
                    Inc(S);
                    Inc(P, 2);
                    Dec(Fl);
                  end;
                end;
              $21:
                if S <= OpBase then
                  T := wtStack
                else
                begin
                  Dec(S);
                  Stk[Base + K] := Stk[S];
                end;
              $22:
                if S <= OpBase then
                  T := wtStack
                else
                  Stk[Base + K] := Stk[S - 1];
              $23:
                if S >= WasmStackMax then
                  T := wtStack
                else if I.M.Globals[K].Ty = 0 then
                  T := wtFloat
                else
                begin
                  Stk[S] := I.Globals[K];
                  Inc(S);
                end;
              $24:
                if S <= OpBase then
                  T := wtStack
                else if I.M.Globals[K].Ty = 0 then
                  T := wtFloat
                else
                begin
                  Dec(S);
                  I.Globals[K] := Stk[S];
                end;
            end;
          end;
        end;
      $41:
        begin
          BT := Code[P];
          if BT >= $80 then
            Hot := False
          else
          begin
            Inc(P);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
            if S >= WasmStackMax then
              T := wtStack
            else
            begin
              Stk[S] := Q;
              Inc(S);
            end;
          end;
        end;
      $45, $50:
        if S <= OpBase then
          T := wtStack
        else
        begin
          A := Stk[S - 1];
          if Op = $45 then
            A := A and $FFFFFFFF;
          if A = 0 then
            Stk[S - 1] := 1
          else
            Stk[S - 1] := 0;
        end;
      $46..$4F, $51..$5A:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          Dec(S);
          if Op <= $4F then
            Stk[S - 1] := CmpOp(Op - $46, A, B, False)
          else
            Stk[S - 1] := CmpOp(Op - $51, A, B, True);
        end;
      $6A, $6B, $6C, $71, $72, $73, $7C, $7D, $7E, $83, $84, $85:
        if S - 2 < OpBase then
          T := wtStack
        else
        begin
          B := Stk[S - 1];
          A := Stk[S - 2];
          case Op of
            $6A: Q := (A + B) and $FFFFFFFF;
            $6B: Q := (A - B) and $FFFFFFFF;
            $6C: Q := (A * B) and $FFFFFFFF;
            $71, $83: Q := A and B;
            $72, $84: Q := A or B;
            $73, $85: Q := A xor B;
            $7C: Q := A + B;
            $7D: Q := A - B;
          else
            Q := A * B;
          end;
          if (Fl > 1) and (Code[P] = $21) and (Code[P + 1] < $80) then
          begin
            { арифметика й local.set разом }
            Dec(S, 2);
            Stk[Base + Code[P + 1]] := Q;
            Inc(P, 2);
            Dec(Fl);
          end
          else
          begin
            Dec(S);
            Stk[S - 1] := Q;
          end;
        end;
{$IFDEF ENDIAN_LITTLE}
      $28, $29:
        begin
          Sz := 4;
          if Op = $29 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S <= OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            Addr := 0;
            if Int64(Stk[S - 1] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 1] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                Stk[S - 1] := PLongWord(@I.Mem[Addr + 1])^
              else
                Stk[S - 1] := PQWord(@I.Mem[Addr + 1])^;
            end;
          end;
        end;
      $36, $37:
        begin
          Sz := 4;
          if Op = $37 then
            Sz := 8;
          if (Code[P] >= $80) or (Code[P + 1] >= $80) then
            Hot := False
          else if S - 2 < OpBase then
            T := wtStack
          else
          begin
            Inc(P, 2);
            if Int64(Stk[S - 2] and $FFFFFFFF) + Int64(Code[P - 1]) + Sz > Length(I.Mem) then
              T := wtMemory
            else
            begin
              Addr := LongInt((Stk[S - 2] and $FFFFFFFF) + Code[P - 1]);
              if Sz = 4 then
                PLongWord(@I.Mem[Addr + 1])^ := LongWord(Stk[S - 1])
              else
                PQWord(@I.Mem[Addr + 1])^ := Stk[S - 1];
              Dec(S, 2);
            end;
          end;
        end;
{$ENDIF}
    else
      Hot := False;
    end;
    if not Hot then
    begin
    OpPos := P - 1;
    Pc := P;
    I.SP := S;
    I.Fuel := Fl;
    case Op of
      $00: T := wtUnreachable;
      $01: ;
      $02, $03:
        begin
          BT := Code[Pc];
          Inc(Pc);
          if Op = $02 then
            PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
          else
            PushLabel(1, Pc, 0);
        end;
      $04:
        begin
          BT := Code[Pc];
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X <> 0 then
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40))
            else if I.M.JElse[OpPos] >= 0 then
            begin
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT <> $40));
              Pc := I.M.JElse[OpPos] + 1;
            end
            else
              Pc := I.M.JEnd[OpPos] + 1;
          end;
        end;
      $05:
        begin
          Dec(I.LP);
          Pc := I.M.JEnd[OpPos] + 1;
        end;
      $0B:
        begin
          if I.LP - 1 = LBase then
            Finish
          else
            Dec(I.LP);
        end;
      $0C:
        begin
          N := LongInt(U32);
          Tgt := I.LP - 1 - N;
          { швидкий шлях: перехід без значень на мітку тієї самої функції }
          if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
            and (I.SP >= I.Labels[Tgt].Height) then
          begin
            I.SP := I.Labels[Tgt].Height;
            Pc := I.Labels[Tgt].Cont;
            if I.Labels[Tgt].Kind = 1 then
              I.LP := Tgt + 1
            else
              I.LP := Tgt;
          end
          else
            Branch(N);
        end;
      $0D:
        begin
          N := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            if LongWord(I.Stack[I.SP]) <> 0 then
            begin
              Tgt := I.LP - 1 - N;
              if (Tgt > LBase) and (Tgt < I.LP) and (I.Labels[Tgt].Arity = 0)
                and (I.SP >= I.Labels[Tgt].Height) then
              begin
                I.SP := I.Labels[Tgt].Height;
                Pc := I.Labels[Tgt].Cont;
                if I.Labels[Tgt].Kind = 1 then
                  I.LP := Tgt + 1
                else
                  I.LP := Tgt;
              end
              else
                Branch(N);
            end;
          end;
        end;
      $0E:
        begin
          Cnt := LongInt(U32);
          X := LongWord(Pop);
          Tgt := 0;
          for K := 0 to Cnt do
          begin
            N := LongInt(U32);
            if ((K < Cnt) and (LongWord(K) = X)) or ((K = Cnt) and (X >= LongWord(Cnt))) then
              Tgt := N;
          end;
          if T = wtNone then
            Branch(Tgt);
        end;
      $0F: Branch(I.LP - 1 - LBase);
      $10:
        begin
          K := LongInt(U32);
          if not TryExecLeafI32Add(K) then
            T := Exec(I, K);
        end;
      $11:
        begin
          K := LongInt(U32);
          Inc(Pc);
          X := LongWord(Pop);
          if T = wtNone then
          begin
            if X >= LongWord(Length(I.M.Table)) then
              T := wtIndex
            else if I.M.Table[X] < 0 then
              T := wtIndex
            else if not SameSig(FuncTy(I.M, I.M.Table[X]), I.M.Types[K]) then
              T := wtSig
            else
              T := Exec(I, I.M.Table[X]);
          end;
        end;
      $1A: Pop;
      $1B:
        begin
          X := LongWord(Pop);
          B := Pop;
          A := Pop;
          if T = wtNone then
          begin
            if X <> 0 then
              Push(A)
            else
              Push(B);
          end;
        end;
      $20:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := I.Stack[Base + K];
            Inc(I.SP);
          end;
        end;
      $21:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            Dec(I.SP);
            I.Stack[Base + K] := I.Stack[I.SP];
          end;
        end;
      $22:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            K := BT;
            Inc(Pc);
          end
          else
            K := LongInt(U32);
          if I.SP <= OpBase then
            T := wtStack
          else
            I.Stack[Base + K] := I.Stack[I.SP - 1];
        end;
      $23:
        begin
          K := LongInt(U32);
          if I.M.Globals[K].Ty = 0 then
            T := wtFloat
          else
            Push(I.Globals[K]);
        end;
      $24:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
          begin
            if I.M.Globals[K].Ty = 0 then
              T := wtFloat
            else
              I.Globals[K] := A;
          end;
        end;
      $28, $29, $2C..$35:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, False, V64);
          if T = wtNone then
          begin
            Q := LoadN(Addr, Sz);
            case Op of
              $2C, $2E: Q := SExt(Q, Sz * 8) and $FFFFFFFF;
              $30, $32, $34: Q := SExt(Q, Sz * 8);
            end;
            Push(Q);
          end;
        end;
      $36, $37, $3A..$3E:
        begin
          Sz := MemSize(Op);
          Addr := MemAddr(Sz, True, V64);
          if T = wtNone then
            StoreN(Addr, Sz, V64);
        end;
      $3F:
        begin
          Inc(Pc);
          Push(QWord(I.Pages));
        end;
      $40:
        begin
          Inc(Pc);
          A := Pop and $FFFFFFFF;
          if T = wtNone then
          begin
            if Int64(I.Pages) + Int64(A) <= I.MaxPages then
            begin
              SetLength(I.Mem, (I.Pages + LongInt(A)) * WasmPage);
              Push(QWord(I.Pages));
              Inc(I.Pages, LongInt(A));
            end
            else
              Push($FFFFFFFF);
          end;
        end;
      $FC:
        begin
          { bulk memory: RTL для wasip1 будує memcpy/memset на memory.copy
            і memory.fill. Порядок операндів на стеку — як у специфікації:
            [dest, src, len] і [dest, value, len]. }
          K := LongInt(U32);
          case K of
            $0A:
              begin
                { memory.copy dst, src: іміденти йдуть у потоці, тож Pc
                  мусить переступити обидва, інакше наступний байт
                  виконався б як опкод. }
                Tgt := LongInt(U32);
                Tgt := LongInt(U32);
                N := LongInt(Pop);          { len }
                Q := Pop;                   { src }
                A := Pop;                   { dest }
                if T = wtNone then
                begin
                  if (Int64(A) + N > Length(I.Mem)) or
                     (Int64(Q) + N > Length(I.Mem)) then
                    T := wtMemory
                  else if N > 0 then
                    Move(I.Mem[LongInt(Q) + 1], I.Mem[LongInt(A) + 1], N);
                end;
              end;
            $0B:
              begin
                Tgt := LongInt(U32);        { mem }
                N := LongInt(Pop);          { len }
                B := Pop and $FF;           { значення байта }
                A := Pop;                   { dest }
                if T = wtNone then
                begin
                  if Int64(A) + N > Length(I.Mem) then
                    T := wtMemory
                  else if N > 0 then
                    FillChar(I.Mem[LongInt(A) + 1], N, Byte(B));
                end;
              end;
            $09: Tgt := LongInt(U32);       { data.drop: сегменти тримаємо }
          else
            T := wtUnreachable;
          end;
        end;
      $41:
        begin
          BT := Code[Pc];
          if BT < $80 then
          begin
            Inc(Pc);
            if (BT and $40) <> 0 then
              Q := QWord(LongWord(LongInt(BT) - 128))
            else
              Q := BT;
          end
          else
            Q := QWord(LongWord(S32));
          if I.SP >= WasmStackMax then
            T := wtStack
          else
          begin
            I.Stack[I.SP] := Q;
            Inc(I.SP);
          end;
        end;
      $42: Push(S64);
      $45, $50:
        begin
          if I.SP <= OpBase then
            T := wtStack
          else
          begin
            A := I.Stack[I.SP - 1];
            if Op = $45 then
              A := A and $FFFFFFFF;
            if A = 0 then
              I.Stack[I.SP - 1] := 1
            else
              I.Stack[I.SP - 1] := 0;
          end;
        end;
      $46..$4F, $51..$5A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            Dec(I.SP);
            if Op <= $4F then
              I.Stack[I.SP - 1] := CmpOp(Op - $46, A, B, False)
            else
              I.Stack[I.SP - 1] := CmpOp(Op - $51, A, B, True);
          end;
        end;
      $67..$69, $79..$7B:
        begin
          A := Pop;
          if T = wtNone then
          begin
            if Op <= $69 then
              Push(UnOp(Op - $67, A, False))
            else
              Push(UnOp(Op - $79, A, True));
          end;
        end;
      $6A..$78, $7C..$8A:
        begin
          if I.SP - 2 < OpBase then
            T := wtStack
          else
          begin
            B := I.Stack[I.SP - 1];
            A := I.Stack[I.SP - 2];
            case Op of
              $6A: Q := (A + B) and $FFFFFFFF;
              $6B: Q := (A - B) and $FFFFFFFF;
              $6C: Q := (A * B) and $FFFFFFFF;
              $71: Q := A and B;
              $72: Q := A or B;
              $73: Q := A xor B;
              $7C: Q := A + B;
              $7D: Q := A - B;
              $7E: Q := A * B;
              $83: Q := A and B;
              $84: Q := A or B;
              $85: Q := A xor B;
            else
              if Op <= $78 then
                T := BinOp(Op - $6A, A, B, False, Q)
              else
                T := BinOp(Op - $7C, A, B, True, Q);
            end;
            if T = wtNone then
            begin
              Dec(I.SP);
              I.Stack[I.SP - 1] := Q;
            end;
          end;
        end;
      $A7:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $AC:
        begin
          A := Pop;
          Push(SExt(A and $FFFFFFFF, 32));
        end;
      $AD:
        begin
          A := Pop;
          Push(A and $FFFFFFFF);
        end;
      $C0:
        begin
          A := Pop;
          Push(SExt(A, 8) and $FFFFFFFF);
        end;
      $C1:
        begin
          A := Pop;
          Push(SExt(A, 16) and $FFFFFFFF);
        end;
      $C2:
        begin
          A := Pop;
          Push(SExt(A, 8));
        end;
      $C3:
        begin
          A := Pop;
          Push(SExt(A, 16));
        end;
      $C4:
        begin
          A := Pop;
          Push(SExt(A, 32));
        end;
    else
      T := wtIndex;
    end;
    P := Pc;
    S := I.SP;
    Fl := I.Fuel;
    end;
  end;
  I.SP := S;
  I.Fuel := Fl;
  Exec := T;
end;

function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of QWord;
  var Res: QWord; var HasRes: Boolean): TWasmTrap;
var
  K, NImp: LongInt;
  Ty: TWasmFuncType;
begin
  Res := 0;
  HasRes := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
  begin
    WasmInvoke := wtIndex;
    Exit;
  end;
  Ty := FuncTy(I.M, Fn);
  if Length(Args) <> Ty.NP then
  begin
    WasmInvoke := wtIndex;
    Exit;
  end;
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  for K := 0 to High(Args) do
  begin
    if Ty.P[K] = $7F then
      I.Stack[I.SP] := Args[K] and $FFFFFFFF
    else
      I.Stack[I.SP] := Args[K];
    Inc(I.SP);
  end;
  WasmInvoke := Exec(I, Fn);
  if (WasmInvoke = wtNone) and (Ty.NR = 1) and (I.SP > 0) then
  begin
    Res := I.Stack[I.SP - 1];
    HasRes := True;
  end;
end;

function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
var
  K, Cap: LongInt;
  Dummy: QWord;
  HasR: Boolean;
  T: TWasmTrap;
  Seg: TWasmSeg;
  J: LongInt;
begin
  I.M := M;
  I.Ctx := Ctx;
  I.HostCall := HostCall;
  I.Fuel := Fuel;
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  SetLength(I.HostOf, Length(M.Imports));
  for K := 0 to High(M.Imports) do
  begin
    I.HostOf[K] := -1;
    if Assigned(Resolve) then
      I.HostOf[K] := Resolve(Ctx, M.Imports[K].ModName, M.Imports[K].Name);
    if I.HostOf[K] < 0 then
    begin
      WasmInstantiate := 'модулю не видано імпорт ' + M.Imports[K].ModName + '.' + M.Imports[K].Name;
      Exit;
    end;
  end;
  SetLength(I.Globals, Length(M.Globals));
  for K := 0 to High(M.Globals) do
    I.Globals[K] := M.Globals[K].Init;
  Cap := MaxPages;
  if (Cap <= 0) or (Cap > WasmPagesCap) then
    Cap := WasmPagesCap;
  SetLength(I.Mem, 0);
  I.Pages := 0;
  I.MaxPages := Cap;
  if M.HasMem then
  begin
    if M.MemMin > Cap then
    begin
      WasmInstantiate := 'пам''яті потрібно ' + IntStr(M.MemMin) + ' сторінок, дозволено ' + IntStr(Cap);
      Exit;
    end;
    if (M.MemMax >= 0) and (M.MemMax < Cap) then
      I.MaxPages := M.MemMax;
    SetLength(I.Mem, M.MemMin * WasmPage);
    I.Pages := M.MemMin;
    for K := 0 to High(M.Segs) do
    begin
      Seg := M.Segs[K];
      if Int64(Seg.Off) + Seg.Len > Length(I.Mem) then
      begin
        WasmInstantiate := 'сегмент даних виходить за пам''ять';
        Exit;
      end;
      for J := 0 to Seg.Len - 1 do
        I.Mem[Seg.Off + J + 1] := Byte(M.Data[Seg.Pos + J]);
    end;
  end;
  if M.StartFunc >= 0 then
  begin
    T := WasmInvoke(I, M.StartFunc, [], Dummy, HasR);
    if T <> wtNone then
    begin
      WasmInstantiate := 'start: ' + WasmTrapText(T);
      Exit;
    end;
  end;
  WasmInstantiate := '';
end;

end.
