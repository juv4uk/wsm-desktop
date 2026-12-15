{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_wasm: рушій WebAssembly для ядра Вишні (ADR 0016, ADR 0032, етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Усі помилки це значення:
  Load і Instantiate повертають текст причини ('' = добре), виконання повертає TWasmTrap.

  Що вміє v0 (свідомо вузько, розширюється, не ламаючись):
    * тип лише i32 (i64/f32/f64 відхиляються під час завантаження з причиною);
    * керування: block, loop, if/else, br, br_if, br_table, return, call, unreachable;
    * змінні: local.get/set/tee, global.get/set;
    * пам'ять: i32.load/store, load8_s/u, store8, memory.size/grow, сегменти даних;
    * арифметика, порівняння, зсуви i32;
    * імпорти функцій через Resolve: що хост не видав, модуль не отримає
      (так права з картки пакета стають можливостями, див. ADR 0016).

  Межі безпеки: «паливо» на кожну інструкцію, ліміт сторінок пам'яті, глибина викликів,
  стек значень і міток фіксованого розміру, кожен доступ до пам'яті перевіряється.

  Чого v0 НЕ робить: повної валідації типів стеку за специфікацією. Структуру (збалансовані
  блоки, індекси міток, локалів, функцій, глобалів, відомі коди операцій) перевіряє Load;
  порушення типів стеку під час виконання ловить Exec (нестача чи переповнення стека це
  trap), але програма з хибною типізацією може дати нісенітний результат, не небезпеку для
  ядра: пам'ять ядра чужому коду недоступна.
}
{$mode objfpc}{$H+}
{$Q-}{$R-}
unit vy_wasm;

interface

const
  WasmPage = 65536;
  WasmStackMax = 4096;
  WasmLabelMax = 1024;
  WasmDepthMax = 200;
  WasmMaxParams = 8;
  WasmLocalsMax = 1024;
  WasmPagesCap = 256;            { стеля пам'яті програми: 16 МіБ }

type
  TWasmTrap = (wtNone, wtUnreachable, wtStack, wtDivZero, wtOverflow, wtMemory, wtFuel,
    wtDepth, wtHost, wtIndex);

  TWasmFuncType = record
    NP: LongInt;
    P: array[0..WasmMaxParams - 1] of Byte;
    NR: LongInt;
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
  end;

  TWasmGlobal = record
    Mut: Boolean;
    Init: LongWord;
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
    HasMem: Boolean;
    MemMin, MemMax: LongInt;     { MemMax = -1, якщо не задано }
    Exps: array of TWasmExport;
    StartFunc: LongInt;          { -1, якщо нема }
    JEnd, JElse: array of LongInt;
  end;

  { Повертає номер хост-функції (>= 0) або -1: модулю цей імпорт не видано. }
  TWasmResolve = function(Ctx: Pointer; const ModName, Name: string): LongInt;
  { Виклик хост-функції. Inst вказує на TWasmInst; хост бачить пам'ять через WasmMem*. }
  TWasmHostCall = function(Ctx: Pointer; Inst: Pointer; HostId: LongInt; Args: PLongWord;
    NArgs: LongInt; out Res: LongWord): TWasmTrap;

  TWasmLabel = record
    Kind: Byte;                  { 0 block, 1 loop, 2 тіло функції }
    Cont, Height, Arity: LongInt;
  end;

  TWasmInst = record
    M: TWasmModule;
    Mem: array of Byte;
    Pages, MaxPages: LongInt;
    Globals: array of LongWord;
    HostOf: array of LongInt;
    Stack: array[0..WasmStackMax - 1] of LongWord;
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
function WasmLoad(const Bytes: AnsiString; out M: TWasmModule): string;
{ Створює екземпляр: резолвить імпорти, виділяє пам'ять, виконує start. '' = добре. }
function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
{ Номер експортованої функції за іменем або -1. }
function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
{ Викликає функцію; Res має сенс, якщо HasRes. Паливо задає I.Fuel до виклику. }
function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of LongWord;
  out Res: LongWord; out HasRes: Boolean): TWasmTrap;
function WasmTrapText(T: TWasmTrap): string;

{ Доступ хоста до пам'яті модуля (з перевіркою меж). }
function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; out Dest: AnsiString): Boolean;
function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: AnsiString): Boolean;

implementation

function WasmTrapText(T: TWasmTrap): string;
begin
  case T of
    wtNone: Result := 'без помилок';
    wtUnreachable: Result := 'досягнуто unreachable';
    wtStack: Result := 'стек: нестача або переповнення';
    wtDivZero: Result := 'ділення на нуль';
    wtOverflow: Result := 'переповнення цілого';
    wtMemory: Result := 'звернення поза пам''яттю';
    wtFuel: Result := 'паливо вичерпано';
    wtDepth: Result := 'надто глибокі виклики';
    wtHost: Result := 'відмова хоста';
    wtIndex: Result := 'хибний індекс';
  end;
end;

function IntStr(V: LongInt): string;
begin
  Str(V, Result);
end;

{ ---------------------------------------------------------------- завантаження }

function WasmLoad(const Bytes: AnsiString; out M: TWasmModule): string;
var
  P, N: LongInt;
  Bad: string;
  NLoc: LongInt;

  function Fail(const Why: string): Boolean;
  begin
    if Bad = '' then
      Bad := Why + ' (зсув ' + IntStr(P - 1) + ')';
    Result := True;
  end;

  function RdByte: Byte;
  begin
    Result := 0;
    if P > N then
    begin
      Fail('обірваний модуль');
      Exit;
    end;
    Result := Byte(Bytes[P]);
    Inc(P);
  end;

  function RdU32: LongWord;
  var
    Sh: LongInt;
    B: Byte;
    Acc: QWord;
  begin
    Result := 0;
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
    Result := LongWord(Acc);
  end;

  function RdS32: LongInt;
  var
    Sh: LongInt;
    B: Byte;
    Acc: Int64;
  begin
    Result := 0;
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
    Result := LongInt(Acc);
  end;

  function RdName: string;
  var
    L, K: LongWord;
  begin
    Result := '';
    L := RdU32;
    if Bad <> '' then
      Exit;
    if (L > 256) or (LongInt(L) > N - P + 1) then
    begin
      Fail('ім''я завелике або обірване');
      Exit;
    end;
    SetLength(Result, L);
    for K := 1 to L do
    begin
      Result[K] := Char(Bytes[P]);
      Inc(P);
    end;
  end;

  { const-вираз: i32.const X end }
  function RdInitExpr: LongWord;
  begin
    Result := 0;
    if RdByte <> $41 then
    begin
      Fail('початкове значення: лише i32.const');
      Exit;
    end;
    Result := LongWord(RdS32);
    if RdByte <> $0B then
      Fail('початкове значення без end');
  end;

  function ValType: Boolean;
  var
    B: Byte;
  begin
    B := RdByte;
    Result := B = $7F;
    if (Bad = '') and not Result then
      Fail('v0 підтримує лише i32 (код типу ' + IntStr(B) + ')');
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
            if (BT <> $40) and (BT <> $7F) then
            begin
              Fail('тип блока: лише порожній чи i32');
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
        $28, $2C, $2D, $36, $3A:
          begin
            RdU32;
            RdU32;
            if (Bad = '') and not M.HasMem then
              Fail('доступ до пам''яті без пам''яті');
          end;
        $3F, $40:
          begin
            if RdByte <> 0 then
              Fail('зарезервований байт memory.size/grow');
            if (Bad = '') and not M.HasMem then
              Fail('memory.* без пам''яті');
          end;
        $41: RdS32;
        $45..$4F, $6A..$78: ;
      else
        Fail('непідтримувана операція 0x' + IntStr(Op));
      end;
    end;
    if (Bad = '') and (D <> 0) then
      Fail('незакритий блок у тілі функції');
    if (Bad = '') and (Body.Stop <= Body.Start) then
      Fail('порожнє тіло функції');
    if (Bad = '') and not FuncEnded then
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
  Result := '';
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
    Exit('не модуль WebAssembly 1.0 (магія чи версія)');
  P := 9;
  Seen := [];
  while (P <= N) and (Bad = '') do
  begin
    SecId := RdByte;
    Sz := RdU32;
    if Bad <> '' then
      Break;
    if LongInt(Sz) > N - P + 1 then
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
            for J := 0 to M.Types[K].NP - 1 do
              if Bad = '' then
              begin
                ValType;
                M.Types[K].P[J] := $7F;
              end;
            M.Types[K].NR := LongInt(RdU32);
            if (Bad = '') and (M.Types[K].NR > 1) then
              Fail('v0: не більше одного результату');
            for J := 0 to M.Types[K].NR - 1 do
              if Bad = '' then
                ValType;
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
      4, 9: P := SecEnd;       { таблиці й елементи (call_indirect) у v0 не використовуються }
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
            ValType;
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
            if (Bad = '') and (LongInt(Sz) > SecEnd - P) then
            begin
              Fail('тіло функції виходить за секцію');
              Break;
            end;
            T0 := P + LongInt(Sz);
            Cnt := LongInt(RdU32);
            NLoc := 0;
            for J := 1 to Cnt do
            begin
              if Bad <> '' then
                Break;
              Fl := RdU32;
              ValType;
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
            M.Segs[K].Off := LongInt(RdInitExpr);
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
        ScanBody(K);
  if (Bad = '') and (M.StartFunc >= Length(M.Imports) + Length(M.Funcs)) then
    Fail('start: функції нема');
  if Bad = '' then
    for K := 0 to High(M.Exps) do
      if (M.Exps[K].Kind = 0) and (M.Exps[K].Idx >= Length(M.Imports) + Length(M.Funcs)) then
        Fail('експорт: функції нема');
  Result := Bad;
end;

function WasmFindExport(const M: TWasmModule; const Name: string): LongInt;
var
  K: LongInt;
begin
  Result := -1;
  for K := 0 to High(M.Exps) do
    if (M.Exps[K].Kind = 0) and (M.Exps[K].Name = Name) then
      Exit(M.Exps[K].Idx);
end;

{ ---------------------------------------------------------------- пам'ять хоста }

function WasmMemRead(const I: TWasmInst; Addr, Len: LongInt; out Dest: AnsiString): Boolean;
var
  K: LongInt;
begin
  Dest := '';
  if (Addr < 0) or (Len < 0) or (Int64(Addr) + Len > Length(I.Mem)) then
    Exit(False);
  SetLength(Dest, Len);
  for K := 0 to Len - 1 do
    Dest[K + 1] := Char(I.Mem[Addr + K]);
  Result := True;
end;

function WasmMemWrite(var I: TWasmInst; Addr: LongInt; const Src: AnsiString): Boolean;
var
  K: LongInt;
begin
  if (Addr < 0) or (Int64(Addr) + Length(Src) > Length(I.Mem)) then
    Exit(False);
  for K := 1 to Length(Src) do
    I.Mem[Addr + K - 1] := Byte(Src[K]);
  Result := True;
end;

{ ---------------------------------------------------------------- виконання }

function Exec(var I: TWasmInst; Fn: LongInt): TWasmTrap;
var
  T: TWasmTrap;
  Pc, Base, LBase, NImp, OpBase, OpPos: LongInt;
  Body: TWasmBody;
  Ty: TWasmFuncType;
  Op, BT: Byte;
  Done: Boolean;
  A, B, X: LongWord;
  SA, SB: LongInt;
  Addr, K, N, Cnt, Tgt: LongInt;
  HostRes: LongWord;

  function Pop: LongWord;
  begin
    if I.SP <= OpBase then
    begin
      T := wtStack;
      Exit(0);
    end;
    Dec(I.SP);
    Result := I.Stack[I.SP];
  end;

  procedure Push(V: LongWord);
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
    Result := 0;
    Sh := 0;
    repeat
      Bt := Byte(I.M.Data[Pc]);
      Inc(Pc);
      Result := Result or (LongWord(Bt and $7F) shl Sh);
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
      Bt := Byte(I.M.Data[Pc]);
      Inc(Pc);
      Acc := Acc or (Int64(Bt and $7F) shl Sh);
      Inc(Sh, 7);
    until ((Bt and $80) = 0) or (Sh >= 35);
    if (Sh < 64) and ((Bt and $40) <> 0) then
      Acc := Acc or (Int64(-1) shl Sh);
    Result := LongInt(Acc);
  end;

  procedure Finish;
  var
    R: LongWord;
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
    if Tg < LBase then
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

  { Читає align+offset, при записі спершу знімає значення (воно лежить над адресою),
    далі адресу; повертає перевірену адресу. }
  function MemAddr(Size: LongInt; IsStore: Boolean; out Val: LongWord): LongInt;
  var
    Off: LongWord;
    Ad: Int64;
  begin
    U32;
    Off := U32;
    Val := 0;
    if IsStore then
      Val := Pop;
    Ad := Int64(Pop) + Int64(Off);
    if (T = wtNone) and (Ad + Size > Length(I.Mem)) then
      T := wtMemory;
    if T <> wtNone then
      Result := 0
    else
      Result := LongInt(Ad);
  end;

  function Bool(Bl: Boolean): LongWord;
  begin
    if Bl then
      Result := 1
    else
      Result := 0;
  end;

begin
  T := wtNone;
  Done := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
    Exit(wtIndex);
  if Fn < NImp then
  begin
    Ty := I.M.Types[I.M.Imports[Fn].TypeIdx];
    if I.SP < Ty.NP then
      Exit(wtStack);
    if not Assigned(I.HostCall) then
      Exit(wtHost);
    HostRes := 0;
    T := I.HostCall(I.Ctx, @I, I.HostOf[Fn], @I.Stack[I.SP - Ty.NP], Ty.NP, HostRes);
    if T <> wtNone then
      Exit(T);
    Dec(I.SP, Ty.NP);
    if Ty.NR = 1 then
    begin
      if I.SP >= WasmStackMax then
        Exit(wtStack);
      I.Stack[I.SP] := HostRes;
      Inc(I.SP);
    end;
    Exit(wtNone);
  end;
  Body := I.M.Bodies[Fn - NImp];
  Ty := I.M.Types[I.M.Funcs[Fn - NImp]];
  if I.Depth >= WasmDepthMax then
    Exit(wtDepth);
  if I.SP < Ty.NP then
    Exit(wtStack);
  Base := I.SP - Ty.NP;
  if Base + Ty.NP + Body.NLocals + 2 >= WasmStackMax then
    Exit(wtStack);
  for K := Ty.NP to Ty.NP + Body.NLocals - 1 do
    I.Stack[Base + K] := 0;
  I.SP := Base + Ty.NP + Body.NLocals;
  OpBase := I.SP;
  Inc(I.Depth);
  LBase := I.LP;
  PushLabel(2, Body.Stop, Ty.NR);
  if T <> wtNone then
    Exit(T);
  Pc := Body.Start;
  while (not Done) and (T = wtNone) do
  begin
    Dec(I.Fuel);
    if I.Fuel <= 0 then
      Exit(wtFuel);
    OpPos := Pc;
    Op := Byte(I.M.Data[Pc]);
    Inc(Pc);
    case Op of
      $00: T := wtUnreachable;
      $01: ;
      $02, $03:
        begin
          BT := Byte(I.M.Data[Pc]);
          Inc(Pc);
          if Op = $02 then
            PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT = $7F))
          else
            PushLabel(1, Pc, 0);
        end;
      $04:
        begin
          BT := Byte(I.M.Data[Pc]);
          Inc(Pc);
          X := Pop;
          if T = wtNone then
          begin
            if X <> 0 then
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT = $7F))
            else if I.M.JElse[OpPos] >= 0 then
            begin
              PushLabel(0, I.M.JEnd[OpPos] + 1, Ord(BT = $7F));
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
      $0C: Branch(LongInt(U32));
      $0D:
        begin
          N := LongInt(U32);
          X := Pop;
          if (T = wtNone) and (X <> 0) then
            Branch(N);
        end;
      $0E:
        begin
          Cnt := LongInt(U32);
          A := Pop;
          Tgt := 0;
          for K := 0 to Cnt do
          begin
            N := LongInt(U32);
            if ((K < Cnt) and (LongWord(K) = A)) or ((K = Cnt) and (A >= LongWord(Cnt))) then
              Tgt := N;
          end;
          if T = wtNone then
            Branch(Tgt);
        end;
      $0F: Branch(I.LP - 1 - LBase);
      $10:
        begin
          K := LongInt(U32);
          T := Exec(I, K);
        end;
      $1A: Pop;
      $1B:
        begin
          X := Pop;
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
          K := LongInt(U32);
          Push(I.Stack[Base + K]);
        end;
      $21:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
            I.Stack[Base + K] := A;
        end;
      $22:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
          begin
            I.Stack[Base + K] := A;
            Push(A);
          end;
        end;
      $23:
        begin
          K := LongInt(U32);
          Push(I.Globals[K]);
        end;
      $24:
        begin
          K := LongInt(U32);
          A := Pop;
          if T = wtNone then
            I.Globals[K] := A;
        end;
      $28:
        begin
          Addr := MemAddr(4, False, X);
          if T = wtNone then
            Push(LongWord(I.Mem[Addr]) or (LongWord(I.Mem[Addr + 1]) shl 8) or
              (LongWord(I.Mem[Addr + 2]) shl 16) or (LongWord(I.Mem[Addr + 3]) shl 24));
        end;
      $2C:
        begin
          Addr := MemAddr(1, False, X);
          if T = wtNone then
            Push(LongWord(LongInt(ShortInt(I.Mem[Addr]))));
        end;
      $2D:
        begin
          Addr := MemAddr(1, False, X);
          if T = wtNone then
            Push(LongWord(I.Mem[Addr]));
        end;
      $36:
        begin
          Addr := MemAddr(4, True, X);
          if T = wtNone then
          begin
            I.Mem[Addr] := Byte(X);
            I.Mem[Addr + 1] := Byte(X shr 8);
            I.Mem[Addr + 2] := Byte(X shr 16);
            I.Mem[Addr + 3] := Byte(X shr 24);
          end;
        end;
      $3A:
        begin
          Addr := MemAddr(1, True, X);
          if T = wtNone then
            I.Mem[Addr] := Byte(X);
        end;
      $3F:
        begin
          Inc(Pc);
          Push(LongWord(I.Pages));
        end;
      $40:
        begin
          Inc(Pc);
          A := Pop;
          if T = wtNone then
          begin
            if Int64(I.Pages) + Int64(A) <= I.MaxPages then
            begin
              SetLength(I.Mem, (I.Pages + LongInt(A)) * WasmPage);
              Push(LongWord(I.Pages));
              Inc(I.Pages, LongInt(A));
            end
            else
              Push($FFFFFFFF);
          end;
        end;
      $41: Push(LongWord(S32));
      $45:
        begin
          A := Pop;
          Push(Bool(A = 0));
        end;
      $46..$4F, $6A..$78:
        begin
          B := Pop;
          A := Pop;
          SA := LongInt(A);
          SB := LongInt(B);
          if T = wtNone then
          begin
            case Op of
              $46: Push(Bool(A = B));
              $47: Push(Bool(A <> B));
              $48: Push(Bool(SA < SB));
              $49: Push(Bool(A < B));
              $4A: Push(Bool(SA > SB));
              $4B: Push(Bool(A > B));
              $4C: Push(Bool(SA <= SB));
              $4D: Push(Bool(A <= B));
              $4E: Push(Bool(SA >= SB));
              $4F: Push(Bool(A >= B));
              $6A: Push(A + B);
              $6B: Push(A - B);
              $6C: Push(LongWord(Int64(A) * Int64(B)));
              $6D:
                if SB = 0 then
                  T := wtDivZero
                else if (SA = LongInt($80000000)) and (SB = -1) then
                  T := wtOverflow
                else
                  Push(LongWord(SA div SB));
              $6E:
                if B = 0 then
                  T := wtDivZero
                else
                  Push(A div B);
              $6F:
                if SB = 0 then
                  T := wtDivZero
                else if SB = -1 then
                  Push(0)
                else
                  Push(LongWord(SA mod SB));
              $70:
                if B = 0 then
                  T := wtDivZero
                else
                  Push(A mod B);
              $71: Push(A and B);
              $72: Push(A or B);
              $73: Push(A xor B);
              $74: Push(A shl (B and 31));
              $75: Push(LongWord(SA shr (B and 31)));
              $76: Push(A shr (B and 31));
              $77:
                if (B and 31) = 0 then
                  Push(A)
                else
                  Push((A shl (B and 31)) or (A shr (32 - (B and 31))));
              $78:
                if (B and 31) = 0 then
                  Push(A)
                else
                  Push((A shr (B and 31)) or (A shl (32 - (B and 31))));
            end;
          end;
        end;
    else
      T := wtIndex;
    end;
  end;
  Result := T;
end;

function WasmInvoke(var I: TWasmInst; Fn: LongInt; const Args: array of LongWord;
  out Res: LongWord; out HasRes: Boolean): TWasmTrap;
var
  K, NImp: LongInt;
  Ty: TWasmFuncType;
begin
  Res := 0;
  HasRes := False;
  NImp := Length(I.M.Imports);
  if (Fn < 0) or (Fn >= NImp + Length(I.M.Funcs)) then
    Exit(wtIndex);
  if Fn < NImp then
    Ty := I.M.Types[I.M.Imports[Fn].TypeIdx]
  else
    Ty := I.M.Types[I.M.Funcs[Fn - NImp]];
  if Length(Args) <> Ty.NP then
    Exit(wtIndex);
  I.SP := 0;
  I.LP := 0;
  I.Depth := 0;
  for K := 0 to High(Args) do
  begin
    I.Stack[I.SP] := Args[K];
    Inc(I.SP);
  end;
  Result := Exec(I, Fn);
  if (Result = wtNone) and (Ty.NR = 1) and (I.SP > 0) then
  begin
    Res := I.Stack[I.SP - 1];
    HasRes := True;
  end;
end;

function WasmInstantiate(const M: TWasmModule; var I: TWasmInst; Resolve: TWasmResolve;
  HostCall: TWasmHostCall; Ctx: Pointer; Fuel: Int64; MaxPages: LongInt): string;
var
  K, Cap: LongInt;
  Dummy: LongWord;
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
      Exit('модулю не видано імпорт ' + M.Imports[K].ModName + '.' + M.Imports[K].Name);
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
      Exit('пам''яті потрібно ' + IntStr(M.MemMin) + ' сторінок, дозволено ' + IntStr(Cap));
    if (M.MemMax >= 0) and (M.MemMax < Cap) then
      I.MaxPages := M.MemMax;
    SetLength(I.Mem, M.MemMin * WasmPage);
    I.Pages := M.MemMin;
    for K := 0 to High(M.Segs) do
    begin
      Seg := M.Segs[K];
      if Int64(Seg.Off) + Seg.Len > Length(I.Mem) then
        Exit('сегмент даних виходить за пам''ять');
      for J := 0 to Seg.Len - 1 do
        I.Mem[Seg.Off + J] := Byte(M.Data[Seg.Pos + J]);
    end;
  end;
  if M.StartFunc >= 0 then
  begin
    T := WasmInvoke(I, M.StartFunc, [], Dummy, HasR);
    if T <> wtNone then
      Exit('start: ' + WasmTrapText(T));
  end;
  Result := '';
end;

end.
