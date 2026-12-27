{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_wasm_load: завантаження й структурна перевірка модуля WebAssembly для ядра Вишні
  (ADR 0016, ADR 0032, етап K4).

  Чиста логіка: без SysUtils, без файлів, без мережі, без винятків, щоб той самий код
  збирався і на хості (тести), і під x86_64-embedded в ядрі. Помилки це значення:
  WasmLoad повертає текст причини ('' = добре).

  Що робить: розбирає секції модуля, перевіряє структуру (збалансовані блоки, індекси
  міток, локалів, функцій, глобалів, відомі коди операцій), будує таблиці переходів
  JEnd/JElse і таблицю елементів. Повної валідації типів стеку за специфікацією не
  робить: порушення типів під час виконання ловить Exec (див. vy_wasm_exec).
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$Q-}{$R-}
unit vy_wasm_load;

interface

uses
  vy_wasm_types, vy_wasm_arith, vy_wasm_exec;

{ Розбирає й перевіряє структуру модуля. '' = добре. }
function WasmLoad(const Bytes: AnsiString; var M: TWasmModule): string;

implementation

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

end.
